//! Accès WebDAV (Nextcloud, ownCloud, tout serveur WebDAV).

use crate::synchro::{Distant, EntreeDistante};
use crate::{Erreur, Resultat};
use base64::Engine;
use quick_xml::Reader;
use quick_xml::events::Event;
use std::collections::{BTreeMap, BTreeSet};
use std::io::Read;
use std::sync::Mutex;
use std::sync::atomic::{AtomicU8, AtomicUsize, Ordering};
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
    dossiers_connus: Mutex<BTreeSet<String>>,
    /// Recherche Nextcloud (SEARCH) : adresse de l'espace DAV et dossier cherché
    /// (« /files/christian/Romans »). None si le serveur n'est pas un Nextcloud.
    recherche: Option<(String, String)>,
    /// Façon de lister qui marche sur ce serveur : 0 = à essayer (recherche, puis
    /// PROPFIND récursif), 1 = PROPFIND récursif, 2 = dossier par dossier seulement.
    methode_liste: AtomicU8,
    /// La dernière liste a été lue d'un seul coup (à vérifier avant de supprimer).
    liste_globale: std::sync::atomic::AtomicBool,
}

/// Transferts simultanés vers le serveur.
const EN_PARALLELE: usize = 5;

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

fn echapper_xml(s: &str) -> String {
    s.replace('&', "&amp;").replace('<', "&lt;").replace('>', "&gt;")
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
        let recherche = Self::espace_nextcloud(&racine, &base);
        Ok(WebDav {
            base,
            racine,
            dossier,
            chemin_base,
            autorisation: format!("Basic {jeton}"),
            recherche,
            agent: config.into(),
            dossiers_connus: Mutex::new(BTreeSet::new()),
            methode_liste: AtomicU8::new(0),
            liste_globale: std::sync::atomic::AtomicBool::new(false),
        })
    }

    /// Espace Nextcloud (…/remote.php/dav/files/<utilisateur>) : adresse où envoyer une
    /// recherche, et dossier cherché tel que Nextcloud le nomme (« /files/<utilisateur>/… »).
    fn espace_nextcloud(racine: &str, base: &str) -> Option<(String, String)> {
        let i = racine.find("/remote.php/dav/files/")?;
        let dav = format!("{}/remote.php/dav/", &racine[..i]);
        let chemin = decoder(&chemin_url(base));
        let j = chemin.find("/remote.php/dav/files/")?;
        let portee = chemin[j + "/remote.php/dav".len()..].trim_end_matches('/').to_string();
        Some((dav, portee))
    }

    fn url(&self, chemin: &str) -> String {
        let c = encoder_chemin(chemin);
        if c.is_empty() { self.base.clone() } else { format!("{}/{c}", self.base) }
    }

    fn requete(&self, methode: &str, url: &str, profondeur: Option<&str>, corps: Option<&[u8]>) -> Resultat<(u16, Vec<u8>)> {
        self.requete_etiquette(methode, url, profondeur, corps).map(|(s, d, _)| (s, d))
    }

    /// Comme [WebDav::requete], avec l'étiquette (ETag) renvoyée par le serveur, s'il y en a une.
    fn requete_etiquette(
        &self,
        methode: &str,
        url: &str,
        profondeur: Option<&str>,
        corps: Option<&[u8]>,
    ) -> Resultat<(u16, Vec<u8>, Option<String>)> {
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
        // Nextcloud et ownCloud donnent OC-ETag ; les autres serveurs, ETag (s'ils le donnent).
        let etiquette = ["oc-etag", "etag"]
            .iter()
            .find_map(|h| rep.headers().get(*h).and_then(|v| v.to_str().ok()))
            .map(|v| v.trim().trim_start_matches("W/").trim_matches('"').to_string())
            .filter(|v| !v.is_empty());
        let mut donnees = vec![];
        rep.body_mut().as_reader().read_to_end(&mut donnees).map_err(erreur)?;
        if statut == 401 {
            return Err(Erreur::Autre("identifiant ou mot de passe refusé par le serveur".into()));
        }
        Ok((statut, donnees, etiquette))
    }

    /// Liste un dossier (profondeur 1). Renvoie (chemin relatif, est_dossier, etag).
    fn propfind(&self, chemin: &str) -> Resultat<Option<Vec<Entree>>> {
        match self.propfind_profondeur(chemin, "1")? {
            (404, _) => Ok(None),
            (207, Some(e)) => Ok(Some(e)),
            (statut, _) => Err(Erreur::Autre(format!("le serveur a répondu {statut} en listant « {chemin} »"))),
        }
    }

    /// PROPFIND d'une profondeur donnée (« 1 » ou « infinity ») : statut, et entrées si 207.
    fn propfind_profondeur(&self, chemin: &str, profondeur: &str) -> Resultat<(u16, Option<Vec<Entree>>)> {
        const CORPS: &str = r#"<?xml version="1.0" encoding="utf-8"?><d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/><d:getetag/><d:getlastmodified/><d:getcontentlength/></d:prop></d:propfind>"#;
        let mut url = self.url(chemin);
        url.push('/');
        let (statut, donnees) = self.requete("PROPFIND", &url, Some(profondeur), Some(CORPS.as_bytes()))?;
        if statut != 207 {
            return Ok((statut, None));
        }
        Ok((207, Some(self.analyser(&donnees)?)))
    }

    /// Recherche Nextcloud : tout le contenu du dossier, en une requête. None si le
    /// serveur la refuse.
    fn rechercher_tout(&self) -> Resultat<Option<Vec<Entree>>> {
        let Some((dav, portee)) = &self.recherche else { return Ok(None) };
        let corps = format!(
            r#"<?xml version="1.0" encoding="UTF-8"?><d:searchrequest xmlns:d="DAV:"><d:basicsearch><d:select><d:prop><d:resourcetype/><d:getetag/><d:getlastmodified/><d:getcontentlength/></d:prop></d:select><d:from><d:scope><d:href>{}</d:href><d:depth>infinity</d:depth></d:scope></d:from><d:where><d:or><d:is-collection/><d:not><d:is-collection/></d:not></d:or></d:where></d:basicsearch></d:searchrequest>"#,
            echapper_xml(portee)
        );
        let req = ureq::http::Request::builder()
            .method("SEARCH")
            .uri(dav.as_str())
            .header("Authorization", &self.autorisation)
            .header("Content-Type", "text/xml; charset=utf-8")
            .body(corps.into_bytes())
            .map_err(erreur)?;
        let Ok(mut rep) = self.agent.run(req) else { return Ok(None) };
        let statut = rep.status().as_u16();
        if statut == 401 {
            return Err(Erreur::Autre("identifiant ou mot de passe refusé par le serveur".into()));
        }
        if statut != 207 {
            return Ok(None);
        }
        let mut donnees = vec![];
        if rep.body_mut().as_reader().read_to_end(&mut donnees).is_err() {
            return Ok(None);
        }
        Ok(self.analyser(&donnees).ok())
    }

    /// Liste dossier par dossier (une requête par dossier) : lent, mais sûr partout.
    /// `depart` : entrées déjà lues (dossier racine), dont on parcourt les sous-dossiers.
    fn lister_par_dossier(&self, depart: Option<Vec<Entree>>) -> Resultat<BTreeMap<String, EntreeDistante>> {
        let mut sortie = BTreeMap::new();
        let mut a_voir = vec![String::new()];
        self.dossiers_connus.lock().unwrap().clear();
        let mut depart = depart;
        while let Some(dossier) = a_voir.pop() {
            let lues = match depart.take() {
                Some(e) => Some(e),
                None => self.propfind(&dossier)?,
            };
            let entrees = match lues {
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
                    self.dossiers_connus.lock().unwrap().insert(rel.clone());
                    a_voir.push(rel);
                } else {
                    sortie.insert(rel, EntreeDistante { etag, modifie, empreinte: None });
                }
            }
        }
        self.liste_globale.store(false, Ordering::Relaxed);
        Ok(sortie)
    }

    /// Range une liste lue d'un seul coup (recherche ou PROPFIND récursif).
    fn ranger(&self, entrees: Vec<Entree>) -> BTreeMap<String, EntreeDistante> {
        let mut sortie = BTreeMap::new();
        let mut dossiers = self.dossiers_connus.lock().unwrap();
        dossiers.clear();
        for (rel, est_dossier, etag, modifie) in entrees {
            if rel.is_empty() {
                continue;
            }
            if est_dossier {
                // Les dossiers parents sont connus eux aussi (la recherche peut les omettre).
                let mut d = rel.as_str();
                loop {
                    dossiers.insert(d.to_string());
                    match d.rsplit_once('/') {
                        Some((p, _)) => d = p,
                        None => break,
                    }
                }
            } else {
                for (i, c) in rel.char_indices() {
                    if c == '/' {
                        dossiers.insert(rel[..i].to_string());
                    }
                }
                sortie.insert(rel, EntreeDistante { etag, modifie, empreinte: None });
            }
        }
        drop(dossiers);
        self.liste_globale.store(true, Ordering::Relaxed);
        sortie
    }

    /// Exécute `travail` sur chaque élément, avec [EN_PARALLELE] transferts à la fois.
    fn en_parallele<T: Sync, R: Send>(&self, elements: &[T], travail: impl Fn(&T) -> R + Sync) -> Vec<R> {
        if elements.len() <= 1 {
            return elements.iter().map(&travail).collect();
        }
        let suivant = AtomicUsize::new(0);
        let resultats: Mutex<Vec<Option<R>>> = Mutex::new((0..elements.len()).map(|_| None).collect());
        std::thread::scope(|s| {
            for _ in 0..EN_PARALLELE.min(elements.len()) {
                s.spawn(|| {
                    loop {
                        let i = suivant.fetch_add(1, Ordering::Relaxed);
                        if i >= elements.len() {
                            break;
                        }
                        let r = travail(&elements[i]);
                        resultats.lock().unwrap()[i] = Some(r);
                    }
                });
            }
        });
        resultats.into_inner().unwrap().into_iter().map(|r| r.unwrap()).collect()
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
            if self.dossiers_connus.lock().unwrap().contains(&courant) {
                continue;
            }
            self.creer_dossier(&courant)?;
        }
        Ok(())
    }

    /// Crée un dossier distant (son parent doit exister) et le retient.
    fn creer_dossier(&self, chemin: &str) -> Resultat<()> {
        let (statut, _) = self.requete("MKCOL", &self.url(chemin), None, None)?;
        if !(statut == 201 || statut == 405 || statut == 200) {
            return Err(Erreur::Autre(format!("impossible de créer le dossier « {chemin} » ({statut})")));
        }
        self.dossiers_connus.lock().unwrap().insert(chemin.to_string());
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
        // 1. Nextcloud : une recherche donne tout le contenu en une seule requête.
        if self.methode_liste.load(Ordering::Relaxed) == 0 {
            match self.rechercher_tout()? {
                // Une recherche vide (dossier neuf, ou index pas à jour) ne prouve rien :
                // on liste autrement.
                Some(e) if e.iter().any(|(rel, dossier, ..)| !dossier && !rel.is_empty()) => return Ok(self.ranger(e)),
                _ => self.methode_liste.store(1, Ordering::Relaxed),
            }
        }
        // 2. PROPFIND récursif (« Depth: infinity »), que beaucoup de serveurs acceptent.
        if self.methode_liste.load(Ordering::Relaxed) <= 1 {
            match self.propfind_profondeur("", "infinity")? {
                (404, _) => {
                    self.creer_base()?;
                    return Ok(BTreeMap::new());
                }
                (207, Some(e)) => {
                    // Certains serveurs répondent comme pour « Depth: 1 » : on le voit à ce
                    // qu'aucune entrée n'est plus profonde qu'un niveau ; on continue alors
                    // dossier par dossier, à partir de cette première réponse.
                    let profond = e.iter().any(|(rel, ..)| rel.contains('/'));
                    let sous_dossiers = e.iter().any(|(rel, dossier, ..)| *dossier && !rel.is_empty());
                    if profond || !sous_dossiers {
                        return Ok(self.ranger(e));
                    }
                    self.methode_liste.store(2, Ordering::Relaxed);
                    return self.lister_par_dossier(Some(e));
                }
                _ => self.methode_liste.store(2, Ordering::Relaxed),
            }
        }
        // 3. Dossier par dossier.
        self.lister_par_dossier(None)
    }

    fn verifier_liste(
        &self,
        liste: BTreeMap<String, EntreeDistante>,
        absents: &BTreeSet<String>,
    ) -> Resultat<BTreeMap<String, EntreeDistante>> {
        if absents.is_empty() || !self.liste_globale.load(Ordering::Relaxed) {
            return Ok(liste);
        }
        // Dossiers où chercher les absents (leur dossier parent).
        let dossiers: BTreeSet<&str> =
            absents.iter().map(|c| c.rsplit_once('/').map(|(d, _)| d).unwrap_or("")).collect();
        let confirmer = || -> Resultat<bool> {
            if dossiers.len() > 12 {
                return Ok(false);
            }
            let lus = self.en_parallele(&dossiers.iter().copied().collect::<Vec<_>>(), |d| self.propfind(d));
            for r in lus {
                if let Some(entrees) = r? {
                    if entrees.iter().any(|(rel, dossier, ..)| !dossier && absents.contains(rel)) {
                        return Ok(false);
                    }
                }
            }
            Ok(true)
        };
        if confirmer()? {
            return Ok(liste);
        }
        // La liste d'un seul coup était incomplète : on n'y fait plus confiance.
        self.methode_liste.store(2, Ordering::Relaxed);
        self.lister_par_dossier(None)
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
        self.ecrire_etiquette(chemin, donnees).map(|_| ())
    }

    fn ecrire_etiquette(&self, chemin: &str, donnees: &[u8]) -> Resultat<Option<String>> {
        self.creer_dossiers(chemin)?;
        let (statut, _, etiquette) = self.requete_etiquette("PUT", &self.url(chemin), None, Some(donnees))?;
        if !(200..300).contains(&statut) {
            return Err(Erreur::Autre(format!("envoi de « {chemin} » refusé ({statut})")));
        }
        Ok(etiquette)
    }

    fn lire_plusieurs(&self, chemins: &[String]) -> Vec<Resultat<(Vec<u8>, Option<String>)>> {
        self.en_parallele(chemins, |c| {
            let (statut, donnees, etiquette) = self.requete_etiquette("GET", &self.url(c), None, None)?;
            if statut != 200 {
                return Err(Erreur::Autre(format!("lecture de « {c} » refusée ({statut})")));
            }
            Ok((donnees, etiquette))
        })
    }

    fn ecrire_plusieurs(&self, fichiers: &[(String, Vec<u8>)]) -> Vec<Resultat<Option<String>>> {
        // Les dossiers d'abord, niveau par niveau (un dossier doit exister avant ses
        // sous-dossiers), en parallèle à l'intérieur d'un niveau.
        let mut a_creer: BTreeMap<usize, BTreeSet<String>> = BTreeMap::new();
        {
            let connus = self.dossiers_connus.lock().unwrap();
            for (c, _) in fichiers {
                for (i, ch) in c.char_indices() {
                    if ch == '/' && !connus.contains(&c[..i]) {
                        a_creer.entry(c[..i].matches('/').count()).or_default().insert(c[..i].to_string());
                    }
                }
            }
        }
        for dossiers in a_creer.values() {
            let dossiers: Vec<&String> = dossiers.iter().collect();
            // Les erreurs éventuelles réapparaissent à l'envoi du fichier (creer_dossiers).
            self.en_parallele(&dossiers, |d| self.creer_dossier(d));
        }
        let mut erreur_dossier: BTreeMap<&str, String> = BTreeMap::new();
        for (c, _) in fichiers {
            if let Err(e) = self.creer_dossiers(c) {
                erreur_dossier.insert(c.as_str(), e.to_string());
            }
        }
        self.en_parallele(fichiers, |(c, d)| match erreur_dossier.get(c.as_str()) {
            Some(e) => Err(Erreur::Autre(e.clone())),
            None => self.ecrire_etiquette(c, d),
        })
    }

    fn supprimer(&self, chemin: &str) -> Resultat<()> {
        let (statut, _) = self.requete("DELETE", &self.url(chemin), None, None)?;
        if !((200..300).contains(&statut) || statut == 404) {
            return Err(Erreur::Autre(format!("suppression de « {chemin} » refusée ({statut})")));
        }
        Ok(())
    }

    fn dossiers(&self) -> BTreeSet<String> {
        self.dossiers_connus.lock().unwrap().clone()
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
        self.dossiers_connus.lock().unwrap().remove(chemin);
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
    fn recherche_nextcloud() {
        let w = WebDav::nouveau("https://cloud.fr", "christian", "x", "Romans/Mes livres").unwrap();
        assert_eq!(
            w.recherche,
            Some(("https://cloud.fr/remote.php/dav/".into(), "/files/christian/Romans/Mes livres".into()))
        );
        assert!(WebDav::direct("https://webdav.pcloud.com/", "a", "b", "G").unwrap().recherche.is_none());
        // Liste d'un seul coup : dossiers parents retenus, fichiers rangés.
        let r = w.ranger(vec![
            ("".into(), true, "r".into(), None),
            ("Le Port/manuscrit/01/s.md".into(), false, "e1".into(), Some(3)),
            ("Le Port/vide".into(), true, "".into(), None),
        ]);
        assert_eq!(r.keys().collect::<Vec<_>>(), ["Le Port/manuscrit/01/s.md"]);
        let d = w.dossiers();
        for c in ["Le Port", "Le Port/manuscrit", "Le Port/manuscrit/01", "Le Port/vide"] {
            assert!(d.contains(c), "{c}");
        }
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

