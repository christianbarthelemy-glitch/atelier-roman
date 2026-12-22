//! Synchronisation bidirectionnelle d'un dossier local avec un stockage distant
//! (Nextcloud par WebDAV, plus tard Google Drive).
//!
//! Principe : on garde, dans `.synchro/etat.json`, l'empreinte (SHA-256) et
//! l'étiquette distante (ETag) de chaque fichier lors de la dernière synchronisation.
//! En comparant avec l'état actuel des deux côtés, on sait qui a changé quoi :
//!  - modifié d'un seul côté → on recopie vers l'autre ;
//!  - modifié des deux côtés → la version la plus récente garde le nom du fichier
//!    (celle du cloud si cet appareil n'avait jamais synchronisé ce fichier)
//!    et l'autre est enregistrée à côté, sous le nom « … (conflit AAAA-MM-JJ HHhMM) … »,
//!    des deux côtés : rien n'est jamais écrasé ;
//!  - supprimé d'un côté et inchangé de l'autre → on supprime ;
//!  - supprimé d'un côté mais modifié de l'autre → on garde la version modifiée.
//!
//! Vérification rapide : après chaque synchronisation, un petit fichier
//! `.graphiarium-synchro.json` est écrit à la racine du dossier distant (appareil,
//! heure, empreinte de tout le contenu). Si, à la synchronisation suivante, son
//! empreinte est celle de notre dernière synchronisation, le cloud n'a pas changé
//! depuis : on ne relit pas la liste de ses fichiers, on n'envoie que ce qui a
//! changé ici (rien du tout si rien n'a changé). L'heure ne sert qu'à l'affichage :
//! les horloges des appareils peuvent différer, l'empreinte fait foi.

use crate::{Erreur, Resultat, ecrire_atomique};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::{Path, PathBuf};

pub const DOSSIER_ETAT: &str = ".synchro";

/// Fichier « dernière synchronisation », à la racine du dossier distant.
pub const MARQUEUR: &str = ".graphiarium-synchro.json";

/// Contenu du fichier « dernière synchronisation ».
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct Marqueur {
    /// Identifiant unique de l'appareil qui a fait la synchronisation.
    pub appareil_id: String,
    /// Nom lisible de l'appareil (« Yoga », « Android »…).
    pub appareil: String,
    /// Heure de la synchronisation (secondes Unix, horloge de cet appareil).
    pub date: i64,
    /// Empreinte de tout le contenu synchronisé (chemins et empreintes des fichiers).
    pub empreinte: String,
}

/// L'appareil qui synchronise.
#[derive(Debug, Clone, Default)]
pub struct Appareil {
    pub id: String,
    pub nom: String,
}

/// Un fichier côté distant.
#[derive(Debug, Clone, PartialEq)]
pub struct EntreeDistante {
    pub etag: String,
    /// Date de dernière modification (secondes Unix), si le serveur la donne.
    pub modifie: Option<i64>,
    /// Empreinte du contenu, quand on la connaît sans lire le fichier (manifeste du cloud).
    pub empreinte: Option<String>,
}

/// Stockage distant (WebDAV, Google Drive…). Chemins relatifs, séparateur `/`.
pub trait Distant {
    /// Tous les fichiers (pas les dossiers), récursivement.
    fn lister(&self) -> Resultat<BTreeMap<String, EntreeDistante>>;
    fn lire(&self, chemin: &str) -> Resultat<Vec<u8>>;
    fn ecrire(&self, chemin: &str, donnees: &[u8]) -> Resultat<()>;
    fn supprimer(&self, chemin: &str) -> Resultat<()>;
    /// Identifie la destination (adresse + dossier), pour repartir de zéro si elle change.
    fn identite(&self) -> String;
    /// Lit un fichier s'il existe (None s'il n'existe pas).
    fn lire_si_present(&self, chemin: &str) -> Resultat<Option<Vec<u8>>> {
        self.lire(chemin).map(Some)
    }
    /// Dossiers vus lors du dernier `lister` (pour retrouver les dossiers restés vides).
    fn dossiers(&self) -> BTreeSet<String> {
        BTreeSet::new()
    }
    /// Vrai si le dossier distant ne contient plus rien (ni fichier ni sous-dossier).
    /// Par défaut : on ne sait pas, on le garde.
    fn dossier_vide(&self, _chemin: &str) -> Resultat<bool> {
        Ok(false)
    }
    /// Supprime un dossier distant vide.
    fn supprimer_dossier(&self, chemin: &str) -> Resultat<()> {
        self.supprimer(chemin)
    }
    /// Envoie un fichier ; renvoie l'étiquette (ETag) que le serveur lui a donnée, s'il l'a dit.
    fn ecrire_etiquette(&self, chemin: &str, donnees: &[u8]) -> Resultat<Option<String>> {
        self.ecrire(chemin, donnees).map(|_| None)
    }
    /// Lit plusieurs fichiers (un résultat par chemin, dans l'ordre : le contenu, et
    /// l'étiquette donnée par le serveur s'il l'a dite). Par défaut l'un après l'autre ;
    /// un stockage en réseau les lit en parallèle.
    fn lire_plusieurs(&self, chemins: &[String]) -> Vec<Resultat<(Vec<u8>, Option<String>)>> {
        chemins.iter().map(|c| self.lire(c).map(|d| (d, None))).collect()
    }
    /// Envoie plusieurs fichiers (un résultat par fichier, dans l'ordre : l'étiquette
    /// donnée par le serveur, si elle est connue).
    fn ecrire_plusieurs(&self, fichiers: &[(String, Vec<u8>)]) -> Vec<Resultat<Option<String>>> {
        fichiers.iter().map(|(c, d)| self.ecrire_etiquette(c, d)).collect()
    }
    /// Après [Distant::lister] : `absents` sont des fichiers connus ici mais absents de la
    /// liste. Si la liste a été lue d'un seul coup (requête récursive), on vérifie qu'ils
    /// manquent vraiment sur le cloud avant de rien supprimer ou écraser ; sinon la liste
    /// est relue dossier par dossier. Renvoie la liste à utiliser.
    fn verifier_liste(
        &self,
        liste: BTreeMap<String, EntreeDistante>,
        _absents: &BTreeSet<String>,
    ) -> Resultat<BTreeMap<String, EntreeDistante>> {
        Ok(liste)
    }
}

/// Nombre de fichiers traités ensemble (lus ou envoyés en parallèle).
const PAQUET: usize = 48;

/// Fichier à envoyer : lu sur le disque au moment de l'envoi, ou déjà en mémoire.
enum Envoi {
    Fichier(PathBuf),
    Donnees(Vec<u8>),
}

/// Dossier du manuscrit d'un roman, ou plus profond (« Roman/manuscrit/01-chapitre ») :
/// seuls ceux-là sont retirés quand ils sont vides. Un chapitre ou un regroupement vide
/// n'est jamais voulu (Graphiarium en crée toujours avec leur fichier `_chapitre.md` ou
/// `_livre.md`) : c'est le reste d'un renommage ou d'une suppression.
fn dossier_du_manuscrit(chemin: &str) -> bool {
    let parties: Vec<&str> = chemin.split('/').collect();
    parties.len() >= 3 && parties[1] == "manuscrit" && parties.iter().all(|p| !p.is_empty())
}

/// Dossiers parents (du plus proche au plus lointain) d'un chemin.
fn parents(chemin: &str) -> impl Iterator<Item = &str> {
    chemin.char_indices().rev().filter(|(_, c)| *c == '/').map(move |(i, _)| &chemin[..i])
}

/// Retire, de bas en haut, les dossiers du manuscrit restés vides sur cet appareil.
fn retirer_dossiers_vides_locaux(racine: &Path, dossier: &Path, rel: &str) -> usize {
    let Ok(entrees) = fs::read_dir(dossier) else { return 0 };
    let mut n = 0;
    for e in entrees.flatten() {
        let p = e.path();
        if !p.is_dir() || p.is_symlink() {
            continue;
        }
        let nom = e.file_name().to_string_lossy().into_owned();
        let sous = if rel.is_empty() { nom } else { format!("{rel}/{nom}") };
        n += retirer_dossiers_vides_locaux(racine, &p, &sous);
        // remove_dir échoue si le dossier n'est pas vide : rien n'est jamais perdu.
        if dossier_du_manuscrit(&sous) && fs::remove_dir(&p).is_ok() {
            n += 1;
        }
    }
    n
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
struct Base {
    empreinte: String,
    etag: String,
    /// Taille et date (millisecondes) du fichier local à la dernière synchronisation :
    /// tant qu'elles n'ont pas changé, on ne relit pas le fichier pour calculer son empreinte.
    #[serde(default)]
    taille: u64,
    #[serde(default)]
    date: i64,
}

/// Fichier « manifeste », à la racine du dossier distant : l'empreinte de chaque
/// fichier du cloud après la dernière synchronisation. Il évite de relire la liste
/// complète du cloud (une requête par dossier) quand un autre appareil l'a modifié.
pub const MANIFESTE: &str = ".graphiarium-manifeste.json";

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
struct Manifeste {
    /// Empreinte globale, la même que celle du fichier « dernière synchronisation ».
    empreinte: String,
    fichiers: BTreeMap<String, String>,
}

/// Taille et date (millisecondes) d'un fichier local.
fn taille_date(p: &Path) -> Option<(u64, i64)> {
    let m = fs::metadata(p).ok()?;
    let date = m.modified().ok()?.duration_since(std::time::UNIX_EPOCH).ok()?.as_millis() as i64;
    Some((m.len(), date))
}

#[derive(Debug, Default, Serialize, Deserialize)]
struct Etat {
    destination: String,
    fichiers: BTreeMap<String, Base>,
}

/// Empreinte de tout un état synchronisé : chemins et empreintes des fichiers.
fn empreinte_globale(fichiers: &BTreeMap<String, Base>) -> String {
    let mut h = Sha256::new();
    for (c, b) in fichiers {
        h.update(c.as_bytes());
        h.update([0]);
        h.update(b.empreinte.as_bytes());
        h.update([b'\n']);
    }
    h.finalize().iter().map(|b| format!("{b:02x}")).collect()
}

/// Résultat d'une synchronisation.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct Rapport {
    pub envoyes: Vec<String>,
    pub recus: Vec<String>,
    pub supprimes_local: Vec<String>,
    pub supprimes_distant: Vec<String>,
    /// Dossiers du manuscrit restés vides, retirés ici ou sur le cloud.
    pub dossiers_retires: usize,
    /// Copies créées pour les conflits (chemin de la copie).
    pub conflits: Vec<String>,
    /// Le cloud n'avait pas changé depuis notre dernière synchronisation : sa liste
    /// de fichiers n'a pas été relue.
    pub rapide: bool,
    /// Le cloud avait changé, mais son manifeste a suffi : sa liste n'a pas été relue.
    pub par_manifeste: bool,
    /// Fichiers locaux relus pour calculer leur empreinte (les autres n'avaient pas changé).
    pub relus: usize,
    /// Fichier « dernière synchronisation » du cloud après celle-ci : le dernier appareil
    /// à avoir modifié le cloud (cet appareil-ci s'il vient d'y changer quelque chose).
    pub marqueur: Option<Marqueur>,
}

pub fn empreinte(donnees: &[u8]) -> String {
    let h = Sha256::digest(donnees);
    h.iter().map(|b| format!("{b:02x}")).collect()
}

/// Fichiers synchronisés : tout sauf les fichiers et dossiers cachés (`.cache`,
/// `.synchro`, fichiers temporaires) et les `*.tmp`.
fn ignore(nom: &str) -> bool {
    nom.starts_with('.') || nom.ends_with(".tmp") || nom.ends_with('~')
}

fn lister_local(racine: &Path) -> Resultat<BTreeMap<String, PathBuf>> {
    fn parcourir(racine: &Path, dossier: &Path, sortie: &mut BTreeMap<String, PathBuf>) -> Resultat<()> {
        if !dossier.exists() {
            return Ok(());
        }
        for e in fs::read_dir(dossier)? {
            let e = e?;
            let nom = e.file_name().to_string_lossy().into_owned();
            if ignore(&nom) {
                continue;
            }
            let p = e.path();
            if p.is_dir() {
                parcourir(racine, &p, sortie)?;
            } else if p.is_file() {
                let rel = p
                    .strip_prefix(racine)
                    .unwrap()
                    .components()
                    .map(|c| c.as_os_str().to_string_lossy().into_owned())
                    .collect::<Vec<_>>()
                    .join("/");
                sortie.insert(rel, p);
            }
        }
        Ok(())
    }
    let mut v = BTreeMap::new();
    parcourir(racine, racine, &mut v)?;
    Ok(v)
}

fn chemin_distant_valide(chemin: &str) -> bool {
    !chemin.is_empty() && chemin.split('/').all(|s| !s.is_empty() && s != "." && s != ".." && !ignore(s))
}

/// Nom de la copie de conflit : `dossier/nom (conflit 2026-12-15 17h20).md`.
fn nom_conflit(chemin: &str, horodatage: &str, existe: impl Fn(&str) -> bool) -> String {
    let (dossier, fichier) = match chemin.rsplit_once('/') {
        Some((d, f)) => (format!("{d}/"), f),
        None => (String::new(), chemin),
    };
    let (base, ext) = match fichier.rsplit_once('.') {
        Some((b, e)) if !b.is_empty() => (b, format!(".{e}")),
        _ => (fichier, String::new()),
    };
    let mut n = 1;
    loop {
        let suffixe = if n == 1 { String::new() } else { format!(" {n}") };
        let c = format!("{dossier}{base} (conflit {horodatage}{suffixe}){ext}");
        if !existe(&c) {
            return c;
        }
        n += 1;
    }
}

/// Journal d'écriture d'un appareil (« Roman/journal/<appareil>.json ») : jamais de
/// conflit à régler à la main, deux versions sont fusionnées jour par jour.
fn est_journal(chemin: &str) -> bool {
    let parties: Vec<&str> = chemin.split('/').collect();
    parties.len() >= 3 && parties[parties.len() - 2] == "journal" && chemin.ends_with(".json")
}

/// Journal d'origine d'une copie de conflit (« x (conflit 2026-12-22 09h13).json » → « x.json »).
fn journal_de_copie(chemin: &str) -> Option<String> {
    let debut = chemin.rfind(" (conflit ")?;
    (est_journal(chemin) && chemin.ends_with(").json")).then(|| format!("{}.json", &chemin[..debut]))
}

/// Fusionne deux versions du journal d'un même appareil. Pour chaque jour, les compteurs
/// ne font que s'accumuler : on garde la version la plus avancée (le plus de temps
/// d'écriture, puis le plus de mots). Les additionner compterait deux fois le même travail.
/// None si l'une des versions n'est pas un journal lisible.
fn fusionner_journaux(a: &[u8], b: &[u8]) -> Option<Vec<u8>> {
    type Jours = BTreeMap<String, serde_json::Map<String, serde_json::Value>>;
    let avance = |j: &serde_json::Map<String, serde_json::Value>| {
        let n = |c: &str| j.get(c).and_then(|v| v.as_i64()).unwrap_or(0);
        (n("secondes"), n("mots"))
    };
    let mut jours: Jours = serde_json::from_slice(a).ok()?;
    let autres: Jours = serde_json::from_slice(b).ok()?;
    for (jour, v) in autres {
        if jours.get(&jour).is_none_or(|x| avance(&v) > avance(x)) {
            jours.insert(jour, v);
        }
    }
    let mut texte = serde_json::to_string_pretty(&jours).ok()?;
    texte.push('\n');
    Some(texte.into_bytes())
}

/// Copies de conflit de journaux laissées par une version précédente : fusionnées dans
/// leur journal d'origine, puis retirées. Une copie illisible est laissée en place.
fn absorber_copies_de_journaux(racine: &Path) -> Resultat<()> {
    for (chemin, copie) in lister_local(racine)? {
        let Some(original) = journal_de_copie(&chemin).map(|o| racine.join(o)) else { continue };
        let donnees = fs::read(&copie)?;
        if original.exists() {
            let actuel = fs::read(&original)?;
            let Some(fusion) = fusionner_journaux(&actuel, &donnees) else { continue };
            if fusion != actuel {
                ecrire_atomique(&original, &fusion)?;
            }
            fs::remove_file(&copie)?;
        } else {
            fs::rename(&copie, &original)?;
        }
    }
    Ok(())
}

/// Synchronise `racine` avec `distant`. `horodatage` sert à nommer les copies de conflit.
pub fn synchroniser(racine: &Path, distant: &dyn Distant, horodatage: &str) -> Resultat<Rapport> {
    synchroniser_suivi(racine, distant, horodatage, &Appareil::default(), false, &|_, _| {})
}

/// Comme [synchroniser], en signalant l'avancement : `suivi(fichiers examinés, total)`
/// (total = 0 pendant la lecture de la liste des fichiers du serveur).
/// `complete` : relire toute la liste du cloud même si son fichier « dernière
/// synchronisation » dit qu'il n'a pas changé.
pub fn synchroniser_suivi(
    racine: &Path,
    distant: &dyn Distant,
    horodatage: &str,
    appareil: &Appareil,
    complete: bool,
    suivi: &dyn Fn(usize, usize),
) -> Resultat<Rapport> {
    suivi(0, 0);
    fs::create_dir_all(racine)?;
    absorber_copies_de_journaux(racine)?;
    let fichier_etat = racine.join(DOSSIER_ETAT).join("etat.json");
    let mut etat: Etat = fs::read_to_string(&fichier_etat)
        .ok()
        .and_then(|t| serde_json::from_str(&t).ok())
        .unwrap_or_default();
    if etat.destination != distant.identite() {
        // Nouvelle destination : aucune base commune, rien ne sera supprimé.
        etat = Etat { destination: distant.identite(), fichiers: BTreeMap::new() };
    }

    let precedente: Option<Marqueur> = distant
        .lire_si_present(MARQUEUR)?
        .and_then(|d| serde_json::from_slice(&d).ok());
    let globale_avant = empreinte_globale(&etat.fichiers);
    // Le cloud est tel que nous l'avons laissé : inutile de relire sa liste.
    let rapide = !complete
        && !etat.fichiers.is_empty()
        && precedente.as_ref().is_some_and(|m| m.empreinte == globale_avant);
    // Sinon, le manifeste du cloud donne l'empreinte de chacun de ses fichiers.
    let manifeste: Option<Manifeste> = if rapide || complete || precedente.is_none() {
        None
    } else {
        distant
            .lire_si_present(MANIFESTE)?
            .and_then(|d| serde_json::from_slice::<Manifeste>(&d).ok())
            .filter(|m| precedente.as_ref().is_some_and(|p| p.empreinte == m.empreinte))
    };
    let par_manifeste = manifeste.is_some();
    let distants: BTreeMap<String, EntreeDistante> = if rapide {
        etat.fichiers
            .iter()
            .map(|(c, b)| {
                (c.clone(), EntreeDistante { etag: b.etag.clone(), modifie: None, empreinte: Some(b.empreinte.clone()) })
            })
            .collect()
    } else if let Some(m) = &manifeste {
        m.fichiers
            .iter()
            .map(|(c, h)| {
                let etag = etat.fichiers.get(c).filter(|b| &b.empreinte == h).map(|b| b.etag.clone()).unwrap_or_default();
                (c.clone(), EntreeDistante { etag, modifie: None, empreinte: Some(h.clone()) })
            })
            .collect()
    } else {
        let liste = distant.lister()?;
        // Fichiers connus ici (ou à la dernière synchronisation) que la liste ne contient
        // pas : ils seraient supprimés ici ou envoyés. On s'assure d'abord que la liste
        // est complète.
        let locaux = lister_local(racine)?;
        let absents: BTreeSet<String> = locaux
            .keys()
            .chain(etat.fichiers.keys())
            .filter(|c| chemin_distant_valide(c) && !liste.contains_key(*c))
            .cloned()
            .collect();
        distant.verifier_liste(liste, &absents)?
    };
    let locaux = lister_local(racine)?;

    // Garde-fou : un dossier distant vide alors qu'on avait synchronisé beaucoup de
    // fichiers ressemble à une erreur (mauvais dossier, serveur vidé) : on ne supprime rien.
    let distant_vide_suspect = !distants.keys().any(|c| chemin_distant_valide(c)) && etat.fichiers.len() > 3;
    if distant_vide_suspect {
        return Err(Erreur::Autre(
            "Le dossier distant est vide alors qu'il contenait vos fichiers lors de la dernière synchronisation. \
             Par sécurité, rien n'a été modifié. Vérifiez l'adresse et le dossier dans les réglages."
                .into(),
        ));
    }

    let mut rapport = Rapport { rapide, par_manifeste, marqueur: precedente.clone(), ..Rapport::default() };
    // Le fichier du cloud a-t-il changé depuis la base ? Par son empreinte si on la
    // connaît (manifeste), sinon par son étiquette.
    let distant_inchange = |base: Option<&Base>, d: &EntreeDistante| match (base, &d.empreinte) {
        (Some(b), Some(h)) => &b.empreinte == h,
        (Some(b), None) => b.etag == d.etag,
        (None, _) => false,
    };
    let mut nouvelle_base: BTreeMap<String, Base> = BTreeMap::new();
    let mut tous: BTreeSet<String> = BTreeSet::new();
    tous.extend(locaux.keys().cloned());
    tous.extend(distants.keys().filter(|c| chemin_distant_valide(c)).cloned());
    tous.extend(etat.fichiers.keys().cloned());
    let mut existants: BTreeSet<String> = tous.clone();

    // Les fichiers sont traités par paquets : les fichiers du cloud à lire pour un paquet
    // sont téléchargés ensemble (en parallèle quand le stockage le permet), et les envois
    // sont faits à la fin, eux aussi en parallèle.
    let mut envois: Vec<(String, Envoi)> = Vec::new();
    // Taille et date de chaque fichier local, relevées avant de lire son contenu : un
    // fichier enregistré pendant la synchronisation sera ainsi vu comme modifié à la suivante.
    let mut releves: BTreeMap<String, (u64, i64)> = BTreeMap::new();
    let liste: Vec<&String> = tous.iter().collect();
    let mut n = 0;
    for paquet in liste.chunks(PAQUET) {
        // 1. Empreintes locales, et fichiers du cloud qu'il faudra lire.
        let mut prepares = Vec::with_capacity(paquet.len());
        let mut a_lire: Vec<String> = Vec::new();
        for &chemin in paquet {
            let base = etat.fichiers.get(chemin);
            // Empreinte locale : relue seulement si la taille ou la date ont changé.
            let local: Option<(String, &PathBuf)> = match locaux.get(chemin) {
                Some(p) => {
                    let releve = taille_date(p);
                    if let Some(r) = releve {
                        releves.insert(chemin.clone(), r);
                    }
                    let connue = base
                        .filter(|b| b.taille > 0 || b.date != 0)
                        .filter(|b| releve == Some((b.taille, b.date)))
                        .map(|b| b.empreinte.clone());
                    let h = match connue {
                        Some(h) => h,
                        None => {
                            rapport.relus += 1;
                            empreinte(&fs::read(p)?)
                        }
                    };
                    Some((h, p))
                }
                None => None,
            };
            let dist = distants.get(chemin).filter(|_| chemin_distant_valide(chemin));
            let lire = match (&local, dist) {
                (None, Some(d)) => !distant_inchange(base, d),
                (Some((h, _)), Some(d)) => !distant_inchange(base, d) && d.empreinte.as_ref() != Some(h),
                _ => false,
            };
            if lire {
                a_lire.push(chemin.clone());
            }
            prepares.push((chemin, base, local, dist));
        }
        let mut recus: BTreeMap<String, Resultat<(Vec<u8>, Option<String>)>> =
            a_lire.iter().cloned().zip(distant.lire_plusieurs(&a_lire)).collect();
        // Contenu d'un fichier du cloud, et son étiquette : celle de la liste, sinon celle
        // donnée à la lecture (fichiers connus par le manifeste, sans étiquette).
        let mut recu = |c: &str, d: &EntreeDistante| -> Resultat<(Vec<u8>, String)> {
            let (donnees, etag) = match recus.remove(c) {
                Some(r) => r?,
                None => (distant.lire(c)?, None),
            };
            let etag = if d.etag.is_empty() { etag.unwrap_or_default() } else { d.etag.clone() };
            Ok((donnees, etag))
        };

        // 2. Décisions, fichier par fichier.
        for (chemin, base, local, dist) in prepares {
            suivi(n, tous.len());
            n += 1;
            let cible = racine.join(chemin);
            match (local, dist) {
                (None, None) => {}
                (Some((h, p)), None) => {
                    if base.is_some_and(|b| b.empreinte == h) {
                        // Supprimé sur le serveur, inchangé ici : on supprime aussi.
                        fs::remove_file(&cible)?;
                        rapport.supprimes_local.push(chemin.clone());
                    } else {
                        envois.push((chemin.clone(), Envoi::Fichier(p.clone())));
                        rapport.envoyes.push(chemin.clone());
                        nouvelle_base.insert(chemin.clone(), Base { empreinte: h, ..Base::default() });
                    }
                }
                (None, Some(d)) => {
                    if distant_inchange(base, d) {
                        // Supprimé ici, inchangé sur le serveur : on supprime là-bas.
                        distant.supprimer(chemin)?;
                        rapport.supprimes_distant.push(chemin.clone());
                    } else {
                        let (donnees, etag) = recu(chemin, d)?;
                        let h_recu = empreinte(&donnees);
                        if base.is_some_and(|b| b.empreinte == h_recu) {
                            // Seule l'étiquette différait : le fichier du cloud n'a pas changé,
                            // la suppression faite ici s'applique.
                            distant.supprimer(chemin)?;
                            rapport.supprimes_distant.push(chemin.clone());
                        } else {
                            ecrire_atomique(&cible, &donnees)?;
                            rapport.recus.push(chemin.clone());
                            nouvelle_base.insert(chemin.clone(), Base { empreinte: h_recu, etag, ..Base::default() });
                        }
                    }
                }
                (Some((h, p)), Some(d)) => {
                    let local_change = base.is_none_or(|b| b.empreinte != h);
                    let distant_change = !distant_inchange(base, d);
                    if !local_change && !distant_change {
                        let mut b = base.unwrap().clone();
                        if b.etag.is_empty() {
                            b.etag = d.etag.clone();
                        }
                        nouvelle_base.insert(chemin.clone(), b);
                    } else if local_change && !distant_change {
                        envois.push((chemin.clone(), Envoi::Fichier(p.clone())));
                        rapport.envoyes.push(chemin.clone());
                        nouvelle_base.insert(chemin.clone(), Base { empreinte: h, ..Base::default() });
                    } else if d.empreinte.as_ref() == Some(&h) {
                        // Même contenu des deux côtés (d'après le manifeste) : rien à échanger.
                        nouvelle_base.insert(chemin.clone(), Base { empreinte: h, etag: d.etag.clone(), ..Base::default() });
                    } else {
                        let (recu, etag) = recu(chemin, d)?;
                        let h_recu = empreinte(&recu);
                        if h_recu == h {
                            // Même contenu des deux côtés.
                            nouvelle_base.insert(chemin.clone(), Base { empreinte: h, etag, ..Base::default() });
                        } else if !local_change {
                            ecrire_atomique(&cible, &recu)?;
                            rapport.recus.push(chemin.clone());
                            nouvelle_base.insert(chemin.clone(), Base { empreinte: h_recu, etag, ..Base::default() });
                        } else if base.is_some_and(|b| b.empreinte == h_recu) {
                            // Faux conflit : l'étiquette du cloud diffère de celle retenue (absente,
                            // ou réécrite par le serveur), mais son contenu est celui de la dernière
                            // synchronisation. Seul cet appareil a modifié le fichier : on l'envoie.
                            envois.push((chemin.clone(), Envoi::Fichier(p.clone())));
                            rapport.envoyes.push(chemin.clone());
                            nouvelle_base.insert(chemin.clone(), Base { empreinte: h, ..Base::default() });
                        } else if let Some(fusion) =
                            est_journal(chemin).then(|| fs::read(p).ok()).flatten().and_then(|l| fusionner_journaux(&l, &recu))
                        {
                            ecrire_atomique(&cible, &fusion)?;
                            releves.remove(chemin);
                            nouvelle_base.insert(chemin.clone(), Base { empreinte: empreinte(&fusion), ..Base::default() });
                            envois.push((chemin.clone(), Envoi::Donnees(fusion)));
                            rapport.envoyes.push(chemin.clone());
                        } else {
                            if let Some(r) = taille_date(p) {
                                releves.insert(chemin.clone(), r);
                            }
                            let donnees = fs::read(p)?;
                            let h = empreinte(&donnees);
                            // Conflit : une version garde le nom, l'autre est gardée à côté, ici et sur
                            // le serveur. Fichier jamais synchronisé depuis cet appareil (nouvel appareil,
                            // modèles ou roman d'exemple recréés) : la version du cloud garde le nom.
                            // Sinon, la plus récente ; sans date distante, la locale.
                            let date_locale = taille_date(&cible).map(|(_, d)| d / 1000);
                            let distant_gagne =
                                base.is_none() || matches!((d.modifie, date_locale), (Some(r), Some(l)) if r > l);
                            let copie = nom_conflit(chemin, horodatage, |c| existants.contains(c));
                            existants.insert(copie.clone());
                            if distant_gagne {
                                ecrire_atomique(&racine.join(&copie), &donnees)?;
                                nouvelle_base.insert(copie.clone(), Base { empreinte: h, ..Base::default() });
                                envois.push((copie.clone(), Envoi::Donnees(donnees)));
                                ecrire_atomique(&cible, &recu)?;
                                rapport.recus.push(chemin.clone());
                                nouvelle_base.insert(chemin.clone(), Base { empreinte: h_recu, etag, ..Base::default() });
                            } else {
                                ecrire_atomique(&racine.join(&copie), &recu)?;
                                nouvelle_base.insert(copie.clone(), Base { empreinte: h_recu, ..Base::default() });
                                envois.push((copie.clone(), Envoi::Donnees(recu)));
                                envois.push((chemin.clone(), Envoi::Donnees(donnees)));
                                rapport.envoyes.push(chemin.clone());
                                nouvelle_base.insert(chemin.clone(), Base { empreinte: h, ..Base::default() });
                            }
                            rapport.conflits.push(copie);
                        }
                    }
                }
            }
        }
    }

    // 3. Envois, par paquets (pour ne pas tout charger en mémoire). L'étiquette (ETag)
    // que le serveur renvoie après chaque envoi est gardée : inutile de relire sa liste.
    let mut sans_etiquette: Vec<String> = Vec::new();
    for paquet in envois.chunks_mut(PAQUET) {
        let mut lots = Vec::with_capacity(paquet.len());
        for (c, e) in paquet.iter_mut() {
            let donnees = match e {
                Envoi::Fichier(p) => {
                    // Le fichier a pu être enregistré de nouveau depuis le calcul de son
                    // empreinte : on retient celle du contenu réellement envoyé.
                    if let Some(r) = taille_date(p) {
                        releves.insert(c.clone(), r);
                    }
                    let d = fs::read(&*p)?;
                    if let Some(b) = nouvelle_base.get_mut(c) {
                        b.empreinte = empreinte(&d);
                    }
                    d
                }
                Envoi::Donnees(d) => std::mem::take(d),
            };
            lots.push((c.clone(), donnees));
        }
        let resultats = distant.ecrire_plusieurs(&lots);
        for ((c, _), r) in lots.iter().zip(resultats) {
            match r? {
                Some(etag) => {
                    if let Some(b) = nouvelle_base.get_mut(c) {
                        b.etag = etag;
                    }
                }
                None => sans_etiquette.push(c.clone()),
            }
        }
    }
    let envoyes: BTreeSet<String> = envois.into_iter().map(|(c, _)| c).collect();

    suivi(tous.len(), tous.len());

    // Dossiers restés vides après un renommage ou une suppression (ici ou sur un autre
    // appareil) : retirés du manuscrit, ici et sur le cloud.
    rapport.dossiers_retires += retirer_dossiers_vides_locaux(racine, racine, "");
    let mut fichiers_distants: BTreeSet<&str> = distants.keys().map(String::as_str).collect();
    for c in &rapport.supprimes_distant {
        fichiers_distants.remove(c.as_str());
    }
    fichiers_distants.extend(envoyes.iter().map(String::as_str));
    let mut candidats: BTreeSet<String> =
        rapport.supprimes_distant.iter().flat_map(|c| parents(c).map(str::to_string).collect::<Vec<_>>()).collect();
    candidats.extend(distant.dossiers());
    let mut candidats: Vec<String> = candidats.into_iter().filter(|d| dossier_du_manuscrit(d)).collect();
    // Les plus profonds d'abord : un parent ne se vide qu'une fois ses sous-dossiers retirés.
    candidats.sort_by_key(|d| std::cmp::Reverse(d.matches('/').count()));
    for d in candidats {
        let prefixe = format!("{d}/");
        if fichiers_distants.iter().any(|f| f.starts_with(&prefixe)) {
            continue;
        }
        if distant.dossier_vide(&d)? {
            distant.supprimer_dossier(&d)?;
            rapport.dossiers_retires += 1;
        }
    }

    // Étiquettes des fichiers envoyés que le serveur n'a pas données à l'envoi : lues
    // après coup (inutiles quand on travaille avec le manifeste, qui donne les empreintes).
    if !sans_etiquette.is_empty() && !rapide && !par_manifeste {
        let apres = distant.lister()?;
        for c in &sans_etiquette {
            if let (Some(b), Some(d)) = (nouvelle_base.get_mut(c), apres.get(c)) {
                b.etag = d.etag.clone();
            }
        }
    }

    // Taille et date des fichiers locaux : celles relevées avant de les lire, ou celles
    // d'après l'écriture pour les fichiers reçus et les copies de conflit.
    let ecrits_ici: BTreeSet<&String> = rapport.recus.iter().collect();
    for (c, b) in nouvelle_base.iter_mut() {
        let releve = releves.get(c).copied().filter(|_| !ecrits_ici.contains(c));
        if let Some((t, d)) = releve.or_else(|| taille_date(&racine.join(c))) {
            b.taille = t;
            b.date = d;
        }
    }

    // Manifeste puis fichier « dernière synchronisation » : réécrits quand le contenu du
    // cloud a changé (ou qu'il n'en avait pas encore).
    let globale = empreinte_globale(&nouvelle_base);
    let manifeste_absent = !rapide && !par_manifeste && distants.get(MANIFESTE).is_none();
    if precedente.as_ref().is_none_or(|m| m.empreinte != globale) || manifeste_absent {
        let m = Manifeste {
            empreinte: globale.clone(),
            fichiers: nouvelle_base.iter().map(|(c, b)| (c.clone(), b.empreinte.clone())).collect(),
        };
        distant.ecrire(MANIFESTE, serde_json::to_string(&m)?.as_bytes())?;
    }
    if precedente.as_ref().is_none_or(|m| m.empreinte != globale) {
        let date = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_secs() as i64)
            .unwrap_or(0);
        let m = Marqueur { appareil_id: appareil.id.clone(), appareil: appareil.nom.clone(), date, empreinte: globale };
        distant.ecrire(MARQUEUR, serde_json::to_string_pretty(&m)?.as_bytes())?;
        rapport.marqueur = Some(m);
    }

    etat.fichiers = nouvelle_base;
    ecrire_atomique(&fichier_etat, serde_json::to_string_pretty(&etat)?.as_bytes())?;
    Ok(rapport)
}

#[cfg(test)]
pub mod tests {
    use super::*;
    use std::cell::RefCell;

    /// Stockage distant en mémoire, pour les tests.
    #[derive(Default)]
    pub struct Memoire {
        pub fichiers: RefCell<BTreeMap<String, (Vec<u8>, u32)>>,
        /// Dates de modification imposées (sinon : aucune date).
        pub dates: RefCell<BTreeMap<String, i64>>,
        compteur: RefCell<u32>,
        /// Nombre de fois où la liste des fichiers a été lue, et de fichiers lus.
        pub listes: RefCell<u32>,
        pub lectures: RefCell<u32>,
        /// Dossiers vides (restes d'anciens renommages).
        pub vides: RefCell<BTreeSet<String>>,
    }

    impl Memoire {
        pub fn poser(&self, c: &str, d: &[u8]) {
            *self.compteur.borrow_mut() += 1;
            let n = *self.compteur.borrow();
            self.fichiers.borrow_mut().insert(c.into(), (d.to_vec(), n));
        }
        pub fn contenu(&self, c: &str) -> Option<String> {
            self.fichiers.borrow().get(c).map(|(d, _)| String::from_utf8_lossy(d).into_owned())
        }
    }

    impl Distant for Memoire {
        fn lister(&self) -> Resultat<BTreeMap<String, EntreeDistante>> {
            *self.listes.borrow_mut() += 1;
            Ok(self.fichiers.borrow().iter().map(|(c, (_, n))| (c.clone(), EntreeDistante { etag: format!("e{n}"), modifie: self.dates.borrow().get(c).copied(), empreinte: None })).collect())
        }
        fn lire(&self, c: &str) -> Resultat<Vec<u8>> {
            *self.lectures.borrow_mut() += 1;
            Ok(self.fichiers.borrow()[c].0.clone())
        }
        fn lire_si_present(&self, c: &str) -> Resultat<Option<Vec<u8>>> {
            Ok(self.fichiers.borrow().get(c).map(|(d, _)| d.clone()))
        }
        fn ecrire(&self, c: &str, d: &[u8]) -> Resultat<()> {
            self.poser(c, d);
            Ok(())
        }
        fn supprimer(&self, c: &str) -> Resultat<()> {
            self.fichiers.borrow_mut().remove(c);
            Ok(())
        }
        fn identite(&self) -> String {
            "memoire".into()
        }
        fn dossiers(&self) -> BTreeSet<String> {
            let mut d: BTreeSet<String> = self.vides.borrow().clone();
            for c in self.fichiers.borrow().keys() {
                d.extend(parents(c).map(str::to_string));
            }
            d
        }
        fn dossier_vide(&self, chemin: &str) -> Resultat<bool> {
            let prefixe = format!("{chemin}/");
            Ok(!self.fichiers.borrow().keys().any(|c| c.starts_with(&prefixe))
                && !self.vides.borrow().iter().any(|c| c.starts_with(&prefixe)))
        }
        fn supprimer_dossier(&self, chemin: &str) -> Resultat<()> {
            self.vides.borrow_mut().remove(chemin);
            Ok(())
        }
    }

    fn lire(r: &Path, c: &str) -> Option<String> {
        fs::read_to_string(r.join(c)).ok()
    }

    #[test]
    fn envoie_recoit_et_ne_perd_jamais_rien() {
        let tmp = tempfile::tempdir().unwrap();
        let (a, b) = (tmp.path().join("A"), tmp.path().join("B"));
        let serveur = Memoire::default();

        // Ordinateur A : premier envoi.
        fs::create_dir_all(a.join("Roman/manuscrit")).unwrap();
        fs::write(a.join("Roman/manuscrit/s1.md"), "un").unwrap();
        fs::write(a.join("Roman/.cache"), "x").unwrap();
        let r = synchroniser(&a, &serveur, "t1").unwrap();
        assert_eq!(r.envoyes, ["Roman/manuscrit/s1.md"]);
        assert!(serveur.contenu("Roman/.cache").is_none());

        // Tablette B : premier téléchargement.
        let r = synchroniser(&b, &serveur, "t1").unwrap();
        assert_eq!(r.recus, ["Roman/manuscrit/s1.md"]);
        assert_eq!(lire(&b, "Roman/manuscrit/s1.md").unwrap(), "un");

        // B modifie, A reçoit.
        fs::write(b.join("Roman/manuscrit/s1.md"), "deux").unwrap();
        synchroniser(&b, &serveur, "t2").unwrap();
        let r = synchroniser(&a, &serveur, "t2").unwrap();
        assert_eq!(r.recus, ["Roman/manuscrit/s1.md"]);
        assert_eq!(lire(&a, "Roman/manuscrit/s1.md").unwrap(), "deux");

        // Rien n'a changé : rien ne se passe, et la liste du cloud n'est même pas relue.
        let listes = *serveur.listes.borrow();
        let r = synchroniser(&a, &serveur, "t3").unwrap();
        assert!(r.rapide);
        assert_eq!(Rapport { rapide: false, marqueur: None, ..r }, Rapport::default());
        assert_eq!(*serveur.listes.borrow(), listes);

        // Les deux modifient le même fichier : conflit, les deux versions sont gardées.
        fs::write(a.join("Roman/manuscrit/s1.md"), "version A").unwrap();
        fs::write(b.join("Roman/manuscrit/s1.md"), "version B").unwrap();
        synchroniser(&b, &serveur, "t4").unwrap();
        let r = synchroniser(&a, &serveur, "2026-12-15 17h20").unwrap();
        assert_eq!(r.conflits, ["Roman/manuscrit/s1 (conflit 2026-12-15 17h20).md"]);
        assert_eq!(lire(&a, "Roman/manuscrit/s1.md").unwrap(), "version A");
        assert_eq!(lire(&a, "Roman/manuscrit/s1 (conflit 2026-12-15 17h20).md").unwrap(), "version B");
        synchroniser(&b, &serveur, "t5").unwrap();
        assert_eq!(lire(&b, "Roman/manuscrit/s1.md").unwrap(), "version A");
        assert_eq!(lire(&b, "Roman/manuscrit/s1 (conflit 2026-12-15 17h20).md").unwrap(), "version B");

        // Suppression sur A : supprimée sur le serveur puis sur B.
        fs::remove_file(a.join("Roman/manuscrit/s1 (conflit 2026-12-15 17h20).md")).unwrap();
        let r = synchroniser(&a, &serveur, "t6").unwrap();
        assert_eq!(r.supprimes_distant.len(), 1);
        let r = synchroniser(&b, &serveur, "t6").unwrap();
        assert_eq!(r.supprimes_local.len(), 1);
        assert!(lire(&b, "Roman/manuscrit/s1 (conflit 2026-12-15 17h20).md").is_none());

        // Supprimé sur A mais modifié sur B : la version modifiée est gardée.
        fs::remove_file(a.join("Roman/manuscrit/s1.md")).unwrap();
        fs::write(b.join("Roman/manuscrit/s1.md"), "version B2").unwrap();
        synchroniser(&b, &serveur, "t7").unwrap();
        let r = synchroniser(&a, &serveur, "t7").unwrap();
        assert_eq!(r.recus, ["Roman/manuscrit/s1.md"]);
        assert_eq!(lire(&a, "Roman/manuscrit/s1.md").unwrap(), "version B2");
    }

    #[test]
    fn refuse_un_serveur_vide_suspect() {
        let tmp = tempfile::tempdir().unwrap();
        let serveur = Memoire::default();
        for i in 0..5 {
            fs::write(tmp.path().join(format!("f{i}.md")), "x").unwrap();
        }
        synchroniser(tmp.path(), &serveur, "t").unwrap();
        serveur.fichiers.borrow_mut().clear();
        assert!(synchroniser(tmp.path(), &serveur, "t").is_err());
        assert!(tmp.path().join("f0.md").exists());
    }

    #[test]
    fn premiere_synchro_avec_fichiers_des_deux_cotes() {
        let tmp = tempfile::tempdir().unwrap();
        let serveur = Memoire::default();
        serveur.poser("a.md", b"pareil");
        serveur.poser("b.md", b"serveur");
        fs::write(tmp.path().join("a.md"), "pareil").unwrap();
        fs::write(tmp.path().join("b.md"), "local").unwrap();
        let r = synchroniser(tmp.path(), &serveur, "t").unwrap();
        assert_eq!(r.conflits, ["b (conflit t).md"]);
        // Nouvel appareil : la version du cloud garde le nom, la locale est mise à côté.
        assert_eq!(lire(tmp.path(), "b.md").unwrap(), "serveur");
        assert_eq!(lire(tmp.path(), "b (conflit t).md").unwrap(), "local");
        assert_eq!(serveur.contenu("b.md").unwrap(), "serveur");
        assert_eq!(serveur.contenu("b (conflit t).md").unwrap(), "local");
    }

    #[test]
    fn en_cas_de_conflit_la_version_la_plus_recente_garde_le_nom() {
        let tmp = tempfile::tempdir().unwrap();
        let serveur = Memoire::default();
        fs::write(tmp.path().join("scene.md"), "v1").unwrap();
        fs::write(tmp.path().join("fiche.md"), "v1").unwrap();
        synchroniser(tmp.path(), &serveur, "t0").unwrap();
        // Modifiés des deux côtés. Serveur : scène datée de 2100 (plus récente),
        // fiche datée de 1971 (plus ancienne que le fichier local).
        serveur.poser("scene.md", b"texte retravaille");
        serveur.dates.borrow_mut().insert("scene.md".into(), 4_102_444_800);
        serveur.poser("fiche.md", b"ancienne fiche");
        serveur.dates.borrow_mut().insert("fiche.md".into(), 31_536_000);
        fs::write(tmp.path().join("scene.md"), "vieux texte").unwrap();
        fs::write(tmp.path().join("fiche.md"), "fiche a jour").unwrap();
        // Modifiés sur le cloud hors de Graphiarium (fichier « dernière synchro » inchangé) :
        // seule une vérification complète les voit.
        let r = synchroniser_suivi(tmp.path(), &serveur, "t", &Appareil::default(), true, &|_, _| {}).unwrap();
        assert_eq!(r.conflits, ["fiche (conflit t).md", "scene (conflit t).md"]);
        assert_eq!(lire(tmp.path(), "scene.md").unwrap(), "texte retravaille");
        assert_eq!(lire(tmp.path(), "scene (conflit t).md").unwrap(), "vieux texte");
        assert_eq!(serveur.contenu("scene.md").unwrap(), "texte retravaille");
        assert_eq!(serveur.contenu("scene (conflit t).md").unwrap(), "vieux texte");
        assert_eq!(lire(tmp.path(), "fiche.md").unwrap(), "fiche a jour");
        assert_eq!(serveur.contenu("fiche.md").unwrap(), "fiche a jour");
        assert_eq!(serveur.contenu("fiche (conflit t).md").unwrap(), "ancienne fiche");
        // La synchronisation suivante ne voit plus rien à faire.
        let r = synchroniser(tmp.path(), &serveur, "t2").unwrap();
        assert!(r.conflits.is_empty() && r.envoyes.is_empty() && r.recus.is_empty(), "{r:?}");
    }

    #[test]
    fn un_nouvel_appareil_ne_remplace_pas_le_travail_du_cloud() {
        // Cas réel : roman d'exemple et modèles recréés sur une tablette, puis
        // première synchronisation avec un cloud où ils ont été retravaillés.
        let tmp = tempfile::tempdir().unwrap();
        let serveur = Memoire::default();
        serveur.poser("Roman/manuscrit/001-le-quai.md", b"texte retravaille");
        fs::create_dir_all(tmp.path().join("Roman/manuscrit")).unwrap();
        fs::write(tmp.path().join("Roman/manuscrit/001-le-quai.md"), "texte d'exemple").unwrap();
        let r = synchroniser(tmp.path(), &serveur, "t").unwrap();
        assert_eq!(r.conflits, ["Roman/manuscrit/001-le-quai (conflit t).md"]);
        assert_eq!(lire(tmp.path(), "Roman/manuscrit/001-le-quai.md").unwrap(), "texte retravaille");
        assert_eq!(serveur.contenu("Roman/manuscrit/001-le-quai.md").unwrap(), "texte retravaille");
    }

    #[test]
    fn verification_rapide_grace_au_fichier_derniere_synchro() {
        let tmp = tempfile::tempdir().unwrap();
        let (a, b) = (tmp.path().join("A"), tmp.path().join("B"));
        let serveur = Memoire::default();
        let yoga = Appareil { id: "id-yoga".into(), nom: "Yoga".into() };
        let tab = Appareil { id: "id-tab".into(), nom: "Tab S8".into() };
        let sync = |r: &Path, app: &Appareil| synchroniser_suivi(r, &serveur, "t", app, false, &|_, _| {}).unwrap();
        fs::create_dir_all(&a).unwrap();
        fs::write(a.join("s1.md"), "un").unwrap();
        fs::write(a.join("s2.md"), "deux").unwrap();
        let r = sync(&a, &yoga);
        assert!(!r.rapide && r.marqueur.as_ref().is_some_and(|m| m.appareil == "Yoga"));
        let m: Marqueur = serde_json::from_str(&serveur.contenu(MARQUEUR).unwrap()).unwrap();
        assert_eq!((m.appareil_id.as_str(), m.appareil.as_str()), ("id-yoga", "Yoga"));
        // Le fichier « dernière synchro » n'est jamais copié dans les romans.
        sync(&b, &tab);
        assert!(!b.join(MARQUEUR).exists());
        assert_eq!(lire(&b, "s2.md").unwrap(), "deux");

        // Rien de changé : ni liste, ni lecture, ni écriture.
        let (listes, lectures, ecrits) = (*serveur.listes.borrow(), *serveur.lectures.borrow(), serveur.fichiers.borrow().len());
        let r = sync(&a, &yoga);
        assert!(r.rapide && r.envoyes.is_empty() && r.recus.is_empty());
        // La tablette n'a rien changé au cloud : le dernier à l'avoir modifié reste Yoga.
        assert_eq!(r.marqueur.unwrap().appareil, "Yoga");
        assert_eq!((*serveur.listes.borrow(), *serveur.lectures.borrow(), serveur.fichiers.borrow().len()), (listes, lectures, ecrits));

        // Modifié ici seulement : on envoie sans relire la liste avant.
        fs::write(a.join("s1.md"), "un bis").unwrap();
        let r = sync(&a, &yoga);
        assert!(r.rapide);
        assert_eq!(r.envoyes, ["s1.md"]);
        assert_eq!(serveur.contenu("s1.md").unwrap(), "un bis");

        // La tablette voit que le cloud a changé (autre empreinte) : vérification complète.
        let r = sync(&b, &tab);
        assert!(!r.rapide);
        assert_eq!(r.recus, ["s1.md"]);
        assert_eq!(r.marqueur.unwrap().appareil, "Yoga");
        // Puis tout le monde est à jour.
        assert!(sync(&a, &yoga).rapide);
        assert!(sync(&b, &tab).rapide);
        // Une vérification complète reste possible.
        let r = synchroniser_suivi(&a, &serveur, "t", &yoga, true, &|_, _| {}).unwrap();
        assert!(!r.rapide && r.recus.is_empty() && r.envoyes.is_empty());
    }

    #[test]
    fn manifeste_et_fichiers_locaux_non_relus() {
        let tmp = tempfile::tempdir().unwrap();
        let (a, b) = (tmp.path().join("A"), tmp.path().join("B"));
        let serveur = Memoire::default();
        let yoga = Appareil { id: "id-yoga".into(), nom: "Yoga".into() };
        let tab = Appareil { id: "id-tab".into(), nom: "Tab S8".into() };
        let sync = |r: &Path, app: &Appareil| synchroniser_suivi(r, &serveur, "t", app, false, &|_, _| {}).unwrap();
        fs::create_dir_all(&a).unwrap();
        for i in 0..10 {
            fs::write(a.join(format!("s{i}.md")), format!("texte {i}")).unwrap();
        }
        sync(&a, &yoga);
        assert!(serveur.contenu(MANIFESTE).is_some());
        assert!(serveur.contenu("s3.md").is_some());
        sync(&b, &tab);

        // Rien de changé ici : aucun fichier local n'est relu.
        let r = sync(&a, &yoga);
        assert!(r.rapide);
        assert_eq!(r.relus, 0);

        // La tablette modifie un fichier et en supprime un autre.
        fs::write(b.join("s1.md"), "texte 1 retravaillé").unwrap();
        fs::remove_file(b.join("s2.md")).unwrap();
        sync(&b, &tab);

        // L'ordinateur suit le manifeste : pas de liste du cloud, un seul fichier lu.
        let (listes, lectures) = (*serveur.listes.borrow(), *serveur.lectures.borrow());
        let r = sync(&a, &yoga);
        assert!(r.par_manifeste && !r.rapide);
        assert_eq!(r.recus, ["s1.md"]);
        assert_eq!(r.supprimes_local, ["s2.md"]);
        assert_eq!(r.relus, 0);
        assert_eq!(*serveur.listes.borrow(), listes);
        assert_eq!(*serveur.lectures.borrow(), lectures + 1);
        assert_eq!(lire(&a, "s1.md").unwrap(), "texte 1 retravaillé");

        // Modifié des deux côtés : conflit, comme avec la liste complète.
        fs::write(a.join("s4.md"), "version A").unwrap();
        fs::write(b.join("s4.md"), "version B").unwrap();
        sync(&b, &tab);
        let r = sync(&a, &yoga);
        assert!(r.par_manifeste);
        assert_eq!(r.relus, 1);
        assert_eq!(r.conflits.len(), 1);
        // Puis tout le monde retombe d'accord.
        sync(&b, &tab);
        let ra = sync(&a, &yoga);
        assert!(ra.rapide && ra.envoyes.is_empty() && ra.recus.is_empty());
        assert_eq!(lire(&a, "s4.md"), lire(&b, "s4.md"));
        // Une vérification complète ne trouve rien à faire.
        let r = synchroniser_suivi(&b, &serveur, "t", &tab, true, &|_, _| {}).unwrap();
        assert!(r.envoyes.is_empty() && r.recus.is_empty() && r.conflits.is_empty(), "{r:?}");
    }

    #[test]
    fn dossiers_vides_du_manuscrit_retires_ici_et_sur_le_cloud() {
        let tmp = tempfile::tempdir().unwrap();
        let (a, b) = (tmp.path().join("A"), tmp.path().join("B"));
        let serveur = Memoire::default();
        let yoga = Appareil { id: "id-yoga".into(), nom: "Yoga".into() };
        let win = Appareil { id: "id-win".into(), nom: "Windows".into() };
        let sync = |r: &Path, app: &Appareil, complete: bool| {
            synchroniser_suivi(r, &serveur, "t", app, complete, &|_, _| {}).unwrap()
        };
        let ancien = a.join("Roman/manuscrit/03-chapitre-1-le-tronc");
        fs::create_dir_all(&ancien).unwrap();
        fs::write(ancien.join("_chapitre.md"), "---\ntitre: Chapitre 1. Le tronc\n---\n").unwrap();
        fs::write(ancien.join("001-scene.md"), "texte").unwrap();
        fs::create_dir_all(a.join("Roman/fiches/lieux")).unwrap();
        sync(&a, &yoga, false);
        sync(&b, &win, false);
        assert!(b.join("Roman/manuscrit/03-chapitre-1-le-tronc/001-scene.md").exists());

        // Renommage du chapitre sur l'ordinateur (le dossier change de nom).
        fs::rename(&ancien, a.join("Roman/manuscrit/03-le-tronc")).unwrap();
        let r = sync(&a, &yoga, false);
        assert_eq!(r.supprimes_distant.len(), 2);
        // Le dossier vidé sur le cloud est retiré (dans la mémoire, il n'existe plus).
        assert!(serveur.dossier_vide("Roman/manuscrit/03-chapitre-1-le-tronc").unwrap());

        // L'autre appareil reçoit le nouveau nom et ne garde pas de dossier vide.
        let r = sync(&b, &win, false);
        assert_eq!(r.supprimes_local.len(), 2);
        assert!(!b.join("Roman/manuscrit/03-chapitre-1-le-tronc").exists());
        assert!(b.join("Roman/manuscrit/03-le-tronc/001-scene.md").exists());
        assert_eq!(r.dossiers_retires, 1);

        // Restes anciens sur le cloud : retirés à la synchronisation complète.
        serveur.vides.borrow_mut().insert("Roman/manuscrit/01-premier-chapitre".into());
        let r = sync(&a, &yoga, true);
        assert_eq!(r.dossiers_retires, 1);
        assert!(serveur.vides.borrow().is_empty());
        // Les dossiers hors du manuscrit (types de fiches vides) restent.
        assert!(a.join("Roman/fiches/lieux").exists());
    }

    fn complete(r: &Path, s: &dyn Distant) -> Rapport {
        synchroniser_suivi(r, s, "t", &Appareil::default(), true, &|_, _| {}).unwrap()
    }

    /// Oublie les étiquettes retenues, comme après un envoi en mode rapide (serveur qui ne
    /// donne pas d'étiquette, ou version antérieure à la 0.36).
    fn oublier_etiquettes(r: &Path) {
        let f = r.join(DOSSIER_ETAT).join("etat.json");
        let mut e: Etat = serde_json::from_str(&fs::read_to_string(&f).unwrap()).unwrap();
        e.fichiers.values_mut().for_each(|b| b.etag.clear());
        fs::write(&f, serde_json::to_string(&e).unwrap()).unwrap();
    }

    #[test]
    fn etiquette_perdue_sans_changement_du_cloud_nest_pas_un_conflit() {
        let tmp = tempfile::tempdir().unwrap();
        let serveur = Memoire::default();
        fs::create_dir_all(tmp.path().join("R/journal")).unwrap();
        let fichiers = ["R/journal/abc.json", "R/scene.md"];
        for c in fichiers {
            fs::write(tmp.path().join(c), "{}").unwrap();
        }
        fs::write(tmp.path().join("R/supprimee.md"), "x").unwrap();
        synchroniser(tmp.path(), &serveur, "t").unwrap();
        oublier_etiquettes(tmp.path());
        for c in fichiers {
            fs::write(tmp.path().join(c), r#"{"2026-12-22": {"mots": 43, "secondes": 1325}}"#).unwrap();
        }
        fs::remove_file(tmp.path().join("R/supprimee.md")).unwrap();
        // Bouton « Synchroniser » : seul cet appareil a changé quelque chose.
        let r = complete(tmp.path(), &serveur);
        assert!(r.conflits.is_empty() && r.recus.is_empty(), "{r:?}");
        assert_eq!(r.envoyes, fichiers);
        assert_eq!(r.supprimes_distant, ["R/supprimee.md"]);
        assert!(serveur.contenu("R/scene.md").unwrap().contains("43"));
    }

    #[test]
    fn journal_modifie_des_deux_cotes_fusionne_par_jour() {
        let tmp = tempfile::tempdir().unwrap();
        let serveur = Memoire::default();
        let j = "R/journal/abc.json";
        fs::create_dir_all(tmp.path().join("R/journal")).unwrap();
        fs::write(tmp.path().join(j), "{}").unwrap();
        synchroniser(tmp.path(), &serveur, "t").unwrap();
        fs::write(tmp.path().join(j), r#"{"2026-12-18": {"mots": 5, "secondes": 10}, "2026-12-22": {"mots": 43, "secondes": 1325}}"#).unwrap();
        serveur.poser(j, br#"{"2026-12-18": {"mots": 90, "secondes": 600}, "2026-12-20": {"mots": 7, "secondes": 60}}"#);
        let r = complete(tmp.path(), &serveur);
        assert!(r.conflits.is_empty(), "{r:?}");
        let v: serde_json::Value = serde_json::from_str(&lire(tmp.path(), j).unwrap()).unwrap();
        assert_eq!(
            v,
            serde_json::json!({"2026-12-18": {"mots": 90, "secondes": 600}, "2026-12-20": {"mots": 7, "secondes": 60}, "2026-12-22": {"mots": 43, "secondes": 1325}})
        );
        assert_eq!(serveur.contenu(j), lire(tmp.path(), j));
        let r = complete(tmp.path(), &serveur);
        assert!(r.envoyes.is_empty() && r.recus.is_empty(), "{r:?}");
        // Journal illisible : on ne devine pas, les deux versions sont gardées.
        fs::write(tmp.path().join(j), "abîmé").unwrap();
        serveur.poser(j, b"{}");
        assert_eq!(complete(tmp.path(), &serveur).conflits.len(), 1);
    }

    #[test]
    fn anciennes_copies_de_conflit_du_journal_absorbees() {
        let tmp = tempfile::tempdir().unwrap();
        let serveur = Memoire::default();
        let copie = "R/journal/abc (conflit 2026-12-22 09h13).json";
        let scene = "R/manuscrit/s (conflit 2026-12-22 09h13).md";
        for (c, t) in [
            ("R/journal/abc.json", r#"{"2026-12-18": {"mots": -1, "secondes": 0}, "2026-12-22": {"mots": 43, "secondes": 1325}}"#),
            (copie, r#"{"2026-12-18": {"mots": -1, "secondes": 0}}"#),
            (scene, "à régler"),
        ] {
            serveur.poser(c, t.as_bytes());
        }
        synchroniser(tmp.path(), &serveur, "t").unwrap();
        synchroniser(tmp.path(), &serveur, "t").unwrap();
        assert!(!tmp.path().join(copie).exists() && serveur.contenu(copie).is_none());
        assert!(serveur.contenu("R/journal/abc.json").unwrap().contains("1325"));
        // Les copies de scènes restent à régler par l'auteur.
        assert!(tmp.path().join(scene).exists());
    }

    /// Stockage pendant l'envoi duquel l'éditeur enregistre de nouveau la scène.
    struct PendantEnvoi {
        m: Memoire,
        fichier: PathBuf,
        fait: RefCell<bool>,
    }

    impl Distant for PendantEnvoi {
        fn lister(&self) -> Resultat<BTreeMap<String, EntreeDistante>> {
            self.m.lister()
        }
        fn lire(&self, c: &str) -> Resultat<Vec<u8>> {
            self.m.lire(c)
        }
        fn lire_si_present(&self, c: &str) -> Resultat<Option<Vec<u8>>> {
            self.m.lire_si_present(c)
        }
        fn ecrire(&self, c: &str, d: &[u8]) -> Resultat<()> {
            if c == "s.md" && !self.fait.replace(true) {
                fs::write(&self.fichier, "deuxième version, plus longue")?;
            }
            self.m.ecrire(c, d)
        }
        fn supprimer(&self, c: &str) -> Resultat<()> {
            self.m.supprimer(c)
        }
        fn identite(&self) -> String {
            "pendant".into()
        }
    }

    #[test]
    fn fichier_enregistre_pendant_la_synchro_part_a_la_suivante() {
        let tmp = tempfile::tempdir().unwrap();
        let f = tmp.path().join("s.md");
        fs::write(&f, "première version").unwrap();
        let s = PendantEnvoi { m: Memoire::default(), fichier: f, fait: RefCell::new(false) };
        synchroniser(tmp.path(), &s, "t").unwrap();
        assert_eq!(s.m.contenu("s.md").unwrap(), "première version");
        let r = synchroniser(tmp.path(), &s, "t").unwrap();
        assert_eq!(r.envoyes, ["s.md"]);
        assert_eq!(s.m.contenu("s.md").unwrap(), "deuxième version, plus longue");
    }

    /// Stockage qui donne l'étiquette à l'envoi, et dont la liste « d'un seul coup » peut
    /// oublier des fichiers (comme une recherche incomplète) : la vérification la corrige.
    struct Oublieux {
        m: Memoire,
        oublier: RefCell<BTreeSet<String>>,
        verifications: RefCell<u32>,
    }

    impl Distant for Oublieux {
        fn lister(&self) -> Resultat<BTreeMap<String, EntreeDistante>> {
            let mut l = self.m.lister()?;
            for c in self.oublier.borrow().iter() {
                l.remove(c);
            }
            Ok(l)
        }
        fn lire(&self, c: &str) -> Resultat<Vec<u8>> {
            self.m.lire(c)
        }
        fn lire_si_present(&self, c: &str) -> Resultat<Option<Vec<u8>>> {
            self.m.lire_si_present(c)
        }
        fn ecrire(&self, c: &str, d: &[u8]) -> Resultat<()> {
            self.m.ecrire(c, d)
        }
        fn ecrire_etiquette(&self, c: &str, d: &[u8]) -> Resultat<Option<String>> {
            self.m.ecrire(c, d)?;
            Ok(Some(format!("e{}", self.m.fichiers.borrow()[c].1)))
        }
        fn supprimer(&self, c: &str) -> Resultat<()> {
            self.m.supprimer(c)
        }
        fn identite(&self) -> String {
            "oublieux".into()
        }
        fn verifier_liste(
            &self,
            liste: BTreeMap<String, EntreeDistante>,
            absents: &BTreeSet<String>,
        ) -> Resultat<BTreeMap<String, EntreeDistante>> {
            *self.verifications.borrow_mut() += 1;
            if absents.iter().any(|c| self.m.fichiers.borrow().contains_key(c)) {
                return self.m.lister();
            }
            Ok(liste)
        }
    }

    #[test]
    fn etiquettes_des_envois_gardees_et_liste_incomplete_verifiee() {
        let tmp = tempfile::tempdir().unwrap();
        let a = tmp.path().join("A");
        let s = Oublieux { m: Memoire::default(), oublier: RefCell::default(), verifications: RefCell::default() };
        fs::create_dir_all(a.join("R/manuscrit")).unwrap();
        fs::write(a.join("R/manuscrit/s1.md"), "un").unwrap();
        fs::write(a.join("R/manuscrit/s2.md"), "deux").unwrap();
        let app = Appareil::default();
        synchroniser_suivi(&a, &s, "t", &app, true, &|_, _| {}).unwrap();
        // L'étiquette donnée à l'envoi suffit : la liste n'est lue qu'une fois.
        assert_eq!(*s.m.listes.borrow(), 1);
        // Synchronisation complète juste après : rien n'est relu ni renvoyé.
        let lectures = *s.m.lectures.borrow();
        let r = synchroniser_suivi(&a, &s, "t", &app, true, &|_, _| {}).unwrap();
        assert!(r.recus.is_empty() && r.envoyes.is_empty(), "{r:?}");
        assert_eq!(*s.m.lectures.borrow(), lectures);
        // La liste oublie s2.md (présent sur le cloud) : il n'est ni supprimé ici, ni renvoyé.
        s.oublier.borrow_mut().insert("R/manuscrit/s2.md".into());
        let r = synchroniser_suivi(&a, &s, "t", &app, true, &|_, _| {}).unwrap();
        assert!(r.supprimes_local.is_empty() && r.envoyes.is_empty(), "{r:?}");
        assert!(a.join("R/manuscrit/s2.md").exists());
        assert!(*s.verifications.borrow() >= 1);
    }
}
