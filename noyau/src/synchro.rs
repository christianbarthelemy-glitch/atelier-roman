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

use crate::{Erreur, Resultat, ecrire_atomique};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::{Path, PathBuf};

pub const DOSSIER_ETAT: &str = ".synchro";

/// Un fichier côté distant.
#[derive(Debug, Clone, PartialEq)]
pub struct EntreeDistante {
    pub etag: String,
    /// Date de dernière modification (secondes Unix), si le serveur la donne.
    pub modifie: Option<i64>,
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
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
struct Base {
    empreinte: String,
    etag: String,
}

#[derive(Debug, Default, Serialize, Deserialize)]
struct Etat {
    destination: String,
    fichiers: BTreeMap<String, Base>,
}

/// Résultat d'une synchronisation.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct Rapport {
    pub envoyes: Vec<String>,
    pub recus: Vec<String>,
    pub supprimes_local: Vec<String>,
    pub supprimes_distant: Vec<String>,
    /// Copies créées pour les conflits (chemin de la copie).
    pub conflits: Vec<String>,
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

/// Synchronise `racine` avec `distant`. `horodatage` sert à nommer les copies de conflit.
pub fn synchroniser(racine: &Path, distant: &dyn Distant, horodatage: &str) -> Resultat<Rapport> {
    synchroniser_suivi(racine, distant, horodatage, &|_, _| {})
}

/// Comme [synchroniser], en signalant l'avancement : `suivi(fichiers examinés, total)`
/// (total = 0 pendant la lecture de la liste des fichiers du serveur).
pub fn synchroniser_suivi(
    racine: &Path,
    distant: &dyn Distant,
    horodatage: &str,
    suivi: &dyn Fn(usize, usize),
) -> Resultat<Rapport> {
    suivi(0, 0);
    fs::create_dir_all(racine)?;
    let fichier_etat = racine.join(DOSSIER_ETAT).join("etat.json");
    let mut etat: Etat = fs::read_to_string(&fichier_etat)
        .ok()
        .and_then(|t| serde_json::from_str(&t).ok())
        .unwrap_or_default();
    if etat.destination != distant.identite() {
        // Nouvelle destination : aucune base commune, rien ne sera supprimé.
        etat = Etat { destination: distant.identite(), fichiers: BTreeMap::new() };
    }

    let distants = distant.lister()?;
    let locaux = lister_local(racine)?;

    // Garde-fou : un dossier distant vide alors qu'on avait synchronisé beaucoup de
    // fichiers ressemble à une erreur (mauvais dossier, serveur vidé) : on ne supprime rien.
    let distant_vide_suspect = distants.is_empty() && etat.fichiers.len() > 3;
    if distant_vide_suspect {
        return Err(Erreur::Autre(
            "Le dossier distant est vide alors qu'il contenait vos fichiers lors de la dernière synchronisation. \
             Par sécurité, rien n'a été modifié. Vérifiez l'adresse et le dossier dans les réglages."
                .into(),
        ));
    }

    let mut rapport = Rapport::default();
    let mut nouvelle_base: BTreeMap<String, Base> = BTreeMap::new();
    let mut envoyes: BTreeSet<String> = BTreeSet::new();
    let mut tous: BTreeSet<String> = BTreeSet::new();
    tous.extend(locaux.keys().cloned());
    tous.extend(distants.keys().filter(|c| chemin_distant_valide(c)).cloned());
    tous.extend(etat.fichiers.keys().cloned());
    let mut existants: BTreeSet<String> = tous.clone();

    for (n, chemin) in tous.iter().enumerate() {
        suivi(n, tous.len());
        let base = etat.fichiers.get(chemin);
        let local = match locaux.get(chemin) {
            Some(p) => {
                let d = fs::read(p)?;
                Some((empreinte(&d), d))
            }
            None => None,
        };
        let dist = distants.get(chemin).filter(|_| chemin_distant_valide(chemin));
        let cible = racine.join(chemin);

        match (local, dist) {
            (None, None) => {}
            (Some((h, donnees)), None) => {
                if base.is_some_and(|b| b.empreinte == h) {
                    // Supprimé sur le serveur, inchangé ici : on supprime aussi.
                    fs::remove_file(&cible)?;
                    rapport.supprimes_local.push(chemin.clone());
                } else {
                    distant.ecrire(chemin, &donnees)?;
                    envoyes.insert(chemin.clone());
                    rapport.envoyes.push(chemin.clone());
                    nouvelle_base.insert(chemin.clone(), Base { empreinte: h, etag: String::new() });
                }
            }
            (None, Some(d)) => {
                if base.is_some_and(|b| b.etag == d.etag) {
                    // Supprimé ici, inchangé sur le serveur : on supprime là-bas.
                    distant.supprimer(chemin)?;
                    rapport.supprimes_distant.push(chemin.clone());
                } else {
                    let donnees = distant.lire(chemin)?;
                    ecrire_atomique(&cible, &donnees)?;
                    rapport.recus.push(chemin.clone());
                    nouvelle_base.insert(chemin.clone(), Base { empreinte: empreinte(&donnees), etag: d.etag.clone() });
                }
            }
            (Some((h, donnees)), Some(d)) => {
                let local_change = base.is_none_or(|b| b.empreinte != h);
                let distant_change = base.is_none_or(|b| b.etag != d.etag);
                if !local_change && !distant_change {
                    nouvelle_base.insert(chemin.clone(), base.unwrap().clone());
                } else if local_change && !distant_change {
                    distant.ecrire(chemin, &donnees)?;
                    envoyes.insert(chemin.clone());
                    rapport.envoyes.push(chemin.clone());
                    nouvelle_base.insert(chemin.clone(), Base { empreinte: h, etag: String::new() });
                } else {
                    let recu = distant.lire(chemin)?;
                    let h_recu = empreinte(&recu);
                    if h_recu == h {
                        // Même contenu des deux côtés.
                        nouvelle_base.insert(chemin.clone(), Base { empreinte: h, etag: d.etag.clone() });
                    } else if !local_change {
                        ecrire_atomique(&cible, &recu)?;
                        rapport.recus.push(chemin.clone());
                        nouvelle_base.insert(chemin.clone(), Base { empreinte: h_recu, etag: d.etag.clone() });
                    } else {
                        // Conflit : une version garde le nom, l'autre est gardée à côté, ici et sur
                        // le serveur. Fichier jamais synchronisé depuis cet appareil (nouvel appareil,
                        // modèles ou roman d'exemple recréés) : la version du cloud garde le nom.
                        // Sinon, la plus récente ; sans date distante, la locale.
                        let date_locale = fs::metadata(&cible)
                            .and_then(|m| m.modified())
                            .ok()
                            .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
                            .map(|d| d.as_secs() as i64);
                        let distant_gagne =
                            base.is_none() || matches!((d.modifie, date_locale), (Some(r), Some(l)) if r > l);
                        let copie = nom_conflit(chemin, horodatage, |c| existants.contains(c));
                        existants.insert(copie.clone());
                        if distant_gagne {
                            ecrire_atomique(&racine.join(&copie), &donnees)?;
                            distant.ecrire(&copie, &donnees)?;
                            envoyes.insert(copie.clone());
                            nouvelle_base.insert(copie.clone(), Base { empreinte: h, etag: String::new() });
                            ecrire_atomique(&cible, &recu)?;
                            rapport.recus.push(chemin.clone());
                            nouvelle_base.insert(chemin.clone(), Base { empreinte: h_recu, etag: d.etag.clone() });
                        } else {
                            ecrire_atomique(&racine.join(&copie), &recu)?;
                            distant.ecrire(&copie, &recu)?;
                            envoyes.insert(copie.clone());
                            nouvelle_base.insert(copie.clone(), Base { empreinte: h_recu, etag: String::new() });
                            distant.ecrire(chemin, &donnees)?;
                            envoyes.insert(chemin.clone());
                            rapport.envoyes.push(chemin.clone());
                            nouvelle_base.insert(chemin.clone(), Base { empreinte: h, etag: String::new() });
                        }
                        rapport.conflits.push(copie);
                    }
                }
            }
        }
    }

    suivi(tous.len(), tous.len());
    // Étiquettes des fichiers envoyés, lues après coup.
    if !envoyes.is_empty() {
        let apres = distant.lister()?;
        for c in &envoyes {
            if let (Some(b), Some(d)) = (nouvelle_base.get_mut(c), apres.get(c)) {
                b.etag = d.etag.clone();
            }
        }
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
            Ok(self.fichiers.borrow().iter().map(|(c, (_, n))| (c.clone(), EntreeDistante { etag: format!("e{n}"), modifie: self.dates.borrow().get(c).copied() })).collect())
        }
        fn lire(&self, c: &str) -> Resultat<Vec<u8>> {
            Ok(self.fichiers.borrow()[c].0.clone())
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

        // Rien n'a changé : rien ne se passe.
        assert_eq!(synchroniser(&a, &serveur, "t3").unwrap(), Rapport::default());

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
        let r = synchroniser(tmp.path(), &serveur, "t").unwrap();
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
}
