//! Accès WebDAV (Nextcloud, ownCloud, tout serveur WebDAV).

use crate::synchro::{Distant, EntreeDistante};
use crate::{Erreur, Resultat};
use base64::Engine;
use quick_xml::Reader;
use quick_xml::events::Event;
use std::cell::RefCell;
use std::collections::{BTreeMap, BTreeSet};
use std::io::Read;
use std::time::Duration;

/// (chemin relatif, est un dossier, etag, date de modification en secondes Unix).
type Entree = (String, bool, String, Option<i64>);

/// Date HTTP (« Tue, 15 Dec 2026 18:39:07 GMT ») en secondes depuis 1970.
pub(crate) fn date_http(texte: &str) -> Option<i64> {
    let morceaux: Vec<&str> = texte.split_whitespace().collect();
    let [_, jour, mois, annee, heure, ..] = morceaux.as_slice() else { return None };
    let jour: i64 = jour.parse().ok()?;
    let annee: i64 = annee.parse().ok()?;
    let mois = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        .iter()
        .position(|m| m.eq_ignore_ascii_case(mois))? as i64
        + 1;
    let hms: Vec<i64> = heure.split(':').map(|x| x.parse().ok()).collect::<Option<_>>()?;
    let [h, mi, se] = hms.as_slice() else { return None };
    // Jours depuis 1970 (algorithme de H. Hinnant, calendrier grégorien).
    let (a, m) = if mois <= 2 { (annee - 1, mois + 9) } else { (annee, mois - 3) };
    let ere = a.div_euclid(400);
    let ae = a - ere * 400;
    let jda = (153 * m + 2) / 5 + jour - 1;
    let jde = ae * 365 + ae / 4 - ae / 100 + jda;
    let jours = ere * 146097 + jde - 719468;
    Some(jours * 86400 + h * 3600 + mi * 60 + se)
}

pub struct WebDav {
    /// URL du dossier distant, sans « / » final, ex. https://cloud.fr/remote.php/dav/files/christian/Romans
    base: String,
    /// URL de l'espace de l'utilisateur (sans le dossier choisi).
    racine: String,
    /// Dossier choisi, encodé (ex. Romans/Mes%20livres).
    dossier: String,
    /// Chemin (décodé) de `base` sur le serveur, pour retrouver les chemins relatifs.
    chemin_base: String,
    autorisation: String,
    agent: ureq::Agent,
    dossiers_connus: RefCell<BTreeSet<String>>,
}

fn erreur(e: impl std::fmt::Display) -> Erreur {
    Erreur::Autre(format!("serveur : {e}"))
}

/// Encode un segment de chemin pour une URL (espaces, accents…).
fn encoder(segment: &str) -> String {
    let mut s = String::new();
    for b in segment.bytes() {
        if b.is_ascii_alphanumeric() || b"-._~".contains(&b) {
            s.push(b as char);
        } else {
            s.push_str(&format!("%{b:02X}"));
        }
    }
    s
}

fn decoder(s: &str) -> String {
    let octets = s.as_bytes();
    let mut v = Vec::with_capacity(octets.len());
    let mut i = 0;
    while i < octets.len() {
        if octets[i] == b'%' && i + 2 < octets.len() {
            if let Ok(b) = u8::from_str_radix(&s[i + 1..i + 3], 16) {
                v.push(b);
                i += 3;
                continue;
            }
        }
        v.push(octets[i]);
        i += 1;
    }
    String::from_utf8_lossy(&v).into_owned()
}

fn encoder_chemin(chemin: &str) -> String {
    chemin.split('/').filter(|s| !s.is_empty()).map(encoder).collect::<Vec<_>>().join("/")
}

/// Partie « chemin » d'une URL (après l'hôte).
fn chemin_url(url: &str) -> String {
    let sans_schema = url.split_once("://").map(|(_, r)| r).unwrap_or(url);
    match sans_schema.find('/') {
        Some(i) => sans_schema[i..].to_string(),
        None => "/".into(),
    }
}

impl WebDav {
    /// `adresse` : adresse du serveur Nextcloud (https://cloud.exemple.fr) ou adresse
    /// WebDAV complète (contenant « remote.php » ou se terminant par « / »).
    pub fn nouveau(adresse: &str, utilisateur: &str, mot_de_passe: &str, dossier: &str) -> Resultat<WebDav> {
        let adresse = Self::verifier_adresse(adresse)?;
        let racine = if adresse.contains("/remote.php/") || adresse.contains("/dav") {
            adresse.to_string()
        } else {
            format!("{adresse}/remote.php/dav/files/{}", encoder(utilisateur.trim()))
        };
        Self::construire(racine, utilisateur, mot_de_passe, dossier)
    }

    /// Serveur WebDAV quelconque (pCloud, Koofr, kDrive, Synology, ownCloud…) :
    /// `adresse` est l'adresse WebDAV complète donnée par le service, utilisée telle quelle.
    pub fn direct(adresse: &str, utilisateur: &str, mot_de_passe: &str, dossier: &str) -> Resultat<WebDav> {
        let racine = Self::verifier_adresse(adresse)?.to_string();
        Self::construire(racine, utilisateur, mot_de_passe, dossier)
    }

    fn verifier_adresse(adresse: &str) -> Resultat<&str> {
        let adresse = adresse.trim().trim_end_matches('/');
        if !(adresse.starts_with("https://") || adresse.starts_with("http://")) {
            return Err(Erreur::Autre("l'adresse du serveur doit commencer par https://".into()));
        }
        Ok(adresse)
    }

    fn construire(racine: String, utilisateur: &str, mot_de_passe: &str, dossier: &str) -> Resultat<WebDav> {
        let dossier = encoder_chemin(dossier.trim());
        let base = if dossier.is_empty() { racine.clone() } else { format!("{racine}/{dossier}") };
        let chemin_base = decoder(&chemin_url(&base)).trim_end_matches('/').to_string();
        let jeton = base64::engine::general_purpose::STANDARD.encode(format!("{}:{}", utilisateur.trim(), mot_de_passe));

        #[allow(deprecated)] // ring suffit ici (pas besoin des algorithmes post-quantiques)
        let _ = rustls::crypto::ring::default_provider().install_default();
        let config = ureq::Agent::config_builder()
            .timeout_global(Some(Duration::from_secs(120)))
            .http_status_as_error(false)
            .allow_non_standard_methods(true)
            .build();
        Ok(WebDav {
            base,
            racine,
            dossier,
            chemin_base,
            autorisation: format!("Basic {jeton}"),
            agent: config.into(),
            dossiers_connus: RefCell::new(BTreeSet::new()),
        })
    }

    fn url(&self, chemin: &str) -> String {
        let c = encoder_chemin(chemin);
        if c.is_empty() { self.base.clone() } else { format!("{}/{c}", self.base) }
    }

    fn requete(&self, methode: &str, url: &str, profondeur: Option<&str>, corps: Option<&[u8]>) -> Resultat<(u16, Vec<u8>)> {
        let mut r = ureq::http::Request::builder()
            .method(methode)
            .uri(url)
            .header("Authorization", &self.autorisation);
        if let Some(p) = profondeur {
            r = r.header("Depth", p).header("Content-Type", "application/xml; charset=utf-8");
        }
        let corps = corps.unwrap_or(&[]).to_vec();
        let req = r.body(corps).map_err(erreur)?;
        let mut rep = self.agent.run(req).map_err(|e| match e {
            ureq::Error::Io(e) => Erreur::Autre(format!("connexion impossible au serveur ({e})")),
            ureq::Error::HostNotFound => Erreur::Autre("serveur introuvable : vérifiez l'adresse".into()),
            autre => erreur(autre),
        })?;
        let statut = rep.status().as_u16();
        let mut donnees = vec![];
        rep.body_mut().as_reader().read_to_end(&mut donnees).map_err(erreur)?;
        if statut == 401 {
            return Err(Erreur::Autre("identifiant ou mot de passe refusé par le serveur".into()));
        }
        Ok((statut, donnees))
    }

    /// Liste un dossier (profondeur 1). Renvoie (chemin relatif, est_dossier, etag).
    fn propfind(&self, chemin: &str) -> Resultat<Option<Vec<Entree>>> {
        const CORPS: &str = r#"<?xml version="1.0" encoding="utf-8"?><d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/><d:getetag/><d:getlastmodified/><d:getcontentlength/></d:prop></d:propfind>"#;
        let mut url = self.url(chemin);
        url.push('/');
        let (statut, donnees) = self.requete("PROPFIND", &url, Some("1"), Some(CORPS.as_bytes()))?;
        if statut == 404 {
            return Ok(None);
        }
        if statut != 207 {
            return Err(Erreur::Autre(format!("le serveur a répondu {statut} en listant « {chemin} »")));
        }
        Ok(Some(self.analyser(&donnees)?))
    }

    fn analyser(&self, xml: &[u8]) -> Resultat<Vec<Entree>> {
        let mut lecteur = Reader::from_reader(xml);
        let mut sortie = vec![];
        let (mut href, mut etag, mut dossier) = (String::new(), String::new(), false);
        let mut modifie = String::new();
        let mut taille = String::new();
        let mut balise = String::new();
        let mut tampon = vec![];
        loop {
            match lecteur.read_event_into(&mut tampon).map_err(erreur)? {
                Event::Start(e) => {
                    balise = String::from_utf8_lossy(e.local_name().as_ref()).into_owned();
                    if balise == "response" {
                        href.clear();
                        etag.clear();
                        modifie.clear();
                        taille.clear();
                        dossier = false;
                    }
                    if balise == "collection" {
                        dossier = true;
                    }
                }
                Event::Empty(e) => {
                    if e.local_name().as_ref() == b"collection" {
                        dossier = true;
                    }
                }
                Event::Text(t) => {
                    let texte = t.unescape().map_err(erreur)?.into_owned();
                    match balise.as_str() {
                        "href" => href.push_str(&texte),
                        "getetag" => etag.push_str(texte.trim_matches('"')),
                        "getlastmodified" => modifie.push_str(&texte),
                        "getcontentlength" => taille.push_str(texte.trim()),
                        _ => {}
                    }
                }
                Event::End(e) => {
                    if e.local_name().as_ref() == b"response" {
                        let complet = decoder(&chemin_url(href.trim()));
                        let rel = complet
                            .trim_end_matches('/')
                            .strip_prefix(&self.chemin_base)
                            .map(|r| r.trim_start_matches('/').to_string());
                        if let Some(rel) = rel {
                            // Serveur sans étiquette (etag) : la date et la taille en tiennent lieu.
                            let etiquette = if etag.is_empty() && !dossier && !modifie.trim().is_empty() {
                                format!("{}/{}", modifie.trim(), taille)
                            } else {
                                etag.clone()
                            };
                            sortie.push((rel, dossier, etiquette, date_http(modifie.trim())));
                        }
                    }
                    balise.clear();
                }
                Event::Eof => break,
                _ => {}
            }
            tampon.clear();
        }
        Ok(sortie)
    }

    fn creer_dossiers(&self, chemin: &str) -> Resultat<()> {
        let segments: Vec<&str> = chemin.split('/').collect();
        let mut courant = String::new();
        for s in &segments[..segments.len().saturating_sub(1)] {
            if !courant.is_empty() {
                courant.push('/');
            }
            courant.push_str(s);
            if self.dossiers_connus.borrow().contains(&courant) {
                continue;
            }
            let (statut, _) = self.requete("MKCOL", &self.url(&courant), None, None)?;
            if !(statut == 201 || statut == 405 || statut == 200) {
                return Err(Erreur::Autre(format!("impossible de créer le dossier « {courant} » ({statut})")));
            }
            self.dossiers_connus.borrow_mut().insert(courant.clone());
        }
        Ok(())
    }

    /// Crée le dossier distant choisi (et ses parents) dans l'espace de l'utilisateur.
    fn creer_base(&self) -> Resultat<()> {
        let mut courant = self.racine.clone();
        for s in self.dossier.split('/').filter(|s| !s.is_empty()) {
            courant.push('/');
            courant.push_str(s);
            let (statut, _) = self.requete("MKCOL", &courant, None, None)?;
            if !(statut == 201 || statut == 405 || statut == 200) {
                return Err(Erreur::Autre(format!(
                    "impossible de créer le dossier distant ({statut}) : vérifiez l'adresse et l'identifiant"
                )));
            }
        }
        Ok(())
    }

    /// Vérifie la connexion ; crée le dossier distant si besoin.
    pub fn tester(&self) -> Resultat<usize> {
        Ok(self.lister()?.len())
    }
}

impl Distant for WebDav {
    fn lister(&self) -> Resultat<BTreeMap<String, EntreeDistante>> {
        let mut sortie = BTreeMap::new();
        let mut a_voir = vec![String::new()];
        self.dossiers_connus.borrow_mut().clear();
        while let Some(dossier) = a_voir.pop() {
            let entrees = match self.propfind(&dossier)? {
                Some(e) => e,
                None if dossier.is_empty() => {
                    self.creer_base()?;
                    return Ok(sortie);
                }
                None => continue,
            };
            for (rel, est_dossier, etag, modifie) in entrees {
                if rel == dossier || rel.is_empty() {
                    continue;
                }
                if est_dossier {
                    self.dossiers_connus.borrow_mut().insert(rel.clone());
                    a_voir.push(rel);
                } else {
                    sortie.insert(rel, EntreeDistante { etag, modifie, empreinte: None });
                }
            }
        }
        Ok(sortie)
    }

    fn lire(&self, chemin: &str) -> Resultat<Vec<u8>> {
        let (statut, donnees) = self.requete("GET", &self.url(chemin), None, None)?;
        if statut != 200 {
            return Err(Erreur::Autre(format!("lecture de « {chemin} » refusée ({statut})")));
        }
        Ok(donnees)
    }

    fn lire_si_present(&self, chemin: &str) -> Resultat<Option<Vec<u8>>> {
        let (statut, donnees) = self.requete("GET", &self.url(chemin), None, None)?;
        match statut {
            200 => Ok(Some(donnees)),
            404 | 410 => Ok(None),
            _ => Err(Erreur::Autre(format!("lecture de « {chemin} » refusée ({statut})"))),
        }
    }

    fn ecrire(&self, chemin: &str, donnees: &[u8]) -> Resultat<()> {
        self.creer_dossiers(chemin)?;
        let (statut, _) = self.requete("PUT", &self.url(chemin), None, Some(donnees))?;
        if !(200..300).contains(&statut) {
            return Err(Erreur::Autre(format!("envoi de « {chemin} » refusé ({statut})")));
        }
        Ok(())
    }

    fn supprimer(&self, chemin: &str) -> Resultat<()> {
        let (statut, _) = self.requete("DELETE", &self.url(chemin), None, None)?;
        if !((200..300).contains(&statut) || statut == 404) {
            return Err(Erreur::Autre(format!("suppression de « {chemin} » refusée ({statut})")));
        }
        Ok(())
    }

    fn dossiers(&self) -> BTreeSet<String> {
        self.dossiers_connus.borrow().clone()
    }

    fn dossier_vide(&self, chemin: &str) -> Resultat<bool> {
        Ok(match self.propfind(chemin)? {
            Some(entrees) => !entrees.iter().any(|(rel, ..)| !rel.is_empty() && rel != chemin),
            None => false,
        })
    }

    fn supprimer_dossier(&self, chemin: &str) -> Resultat<()> {
        let url = format!("{}/", self.url(chemin));
        let (statut, _) = self.requete("DELETE", &url, None, None)?;
        if !((200..300).contains(&statut) || statut == 404) {
            return Err(Erreur::Autre(format!("suppression du dossier « {chemin} » refusée ({statut})")));
        }
        self.dossiers_connus.borrow_mut().remove(chemin);
        Ok(())
    }

    fn identite(&self) -> String {
        self.base.clone()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn adresses() {
        let w = WebDav::nouveau("https://cloud.exemple.fr/", "christian", "x", "Romans/Mes livres").unwrap();
        assert_eq!(w.base, "https://cloud.exemple.fr/remote.php/dav/files/christian/Romans/Mes%20livres");
        assert_eq!(w.chemin_base, "/remote.php/dav/files/christian/Romans/Mes livres");
        assert_eq!(w.url("Le Port/manuscrit/001-é.md"), format!("{}/Le%20Port/manuscrit/001-%C3%A9.md", w.base));
        assert_eq!(decoder("Le%20Port%C3%A9"), "Le Porté");
        assert!(WebDav::nouveau("cloud.fr", "a", "b", "R").is_err());
        // WebDAV quelconque : l'adresse est prise telle quelle.
        let d = WebDav::direct("https://webdav.pcloud.com/", "moi@x.fr", "p", "Graphiarium").unwrap();
        assert_eq!(d.base, "https://webdav.pcloud.com/Graphiarium");
        assert_eq!(d.chemin_base, "/Graphiarium");
        let xml = br#"<?xml version="1.0"?><d:multistatus xmlns:d="DAV:"><d:response><d:href>/Graphiarium/a.md</d:href><d:propstat><d:prop><d:resourcetype/><d:getlastmodified>Thu, 01 Jan 1970 00:00:10 GMT</d:getlastmodified><d:getcontentlength>42</d:getcontentlength></d:prop></d:propstat></d:response></d:multistatus>"#;
        assert_eq!(d.analyser(xml).unwrap(), [("a.md".into(), false, "Thu, 01 Jan 1970 00:00:10 GMT/42".into(), Some(10))]);
    }

    #[test]
    fn analyse_une_reponse_propfind() {
        let w = WebDav::nouveau("https://c.fr", "u", "p", "Romans").unwrap();
        let xml = br#"<?xml version="1.0"?>
<d:multistatus xmlns:d="DAV:"><d:response><d:href>/remote.php/dav/files/u/Romans/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype><d:getetag>"r"</d:getetag></d:prop></d:propstat></d:response>
<d:response><d:href>/remote.php/dav/files/u/Romans/Le%20Port/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat></d:response>
<d:response><d:href>https://c.fr/remote.php/dav/files/u/Romans/projet.json</d:href><d:propstat><d:prop><d:resourcetype/><d:getetag>&quot;abc&quot;</d:getetag><d:getlastmodified>Tue, 15 Dec 2026 18:39:07 GMT</d:getlastmodified></d:prop></d:propstat></d:response>
</d:multistatus>"#;
        let r = w.analyser(xml).unwrap();
        assert_eq!(
            r,
            [
                ("".into(), true, "r".into(), None),
                ("Le Port".into(), true, "".into(), None),
                ("projet.json".into(), false, "abc".into(), Some(1_797_359_947))
            ]
        );
        assert_eq!(date_http("Thu, 01 Jan 1970 00:00:10 GMT"), Some(10));
        assert_eq!(date_http("n'importe quoi"), None);
    }
}

