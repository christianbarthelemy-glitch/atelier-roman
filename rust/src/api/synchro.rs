//! Synchronisation du dossier des romans avec Nextcloud (WebDAV).

use atelier_noyau::{synchro, webdav::WebDav};
use std::path::Path;
use std::sync::atomic::{AtomicU32, Ordering};

/// Avancement de la synchronisation en cours : fichiers examinés et total (0 = liste en cours de lecture).
static FAITS: AtomicU32 = AtomicU32::new(0);
static TOTAL: AtomicU32 = AtomicU32::new(0);

pub struct AvancementSynchro {
    pub faits: u32,
    pub total: u32,
}

/// Avancement de la synchronisation en cours (à interroger régulièrement pendant qu'elle tourne).
#[flutter_rust_bridge::frb(sync)]
pub fn avancement_synchro() -> AvancementSynchro {
    AvancementSynchro { faits: FAITS.load(Ordering::Relaxed), total: TOTAL.load(Ordering::Relaxed) }
}

/// Serveur Nextcloud (adresse du site) ou WebDAV quelconque (adresse WebDAV complète).
fn serveur(nextcloud: bool, adresse: &str, utilisateur: &str, mot_de_passe: &str, dossier: &str) -> Result<WebDav, String> {
    if nextcloud {
        WebDav::nouveau(adresse, utilisateur, mot_de_passe, dossier)
    } else {
        WebDav::direct(adresse, utilisateur, mot_de_passe, dossier)
    }
    .map_err(|e| e.to_string())
}

pub struct RapportSynchro {
    pub envoyes: u32,
    pub recus: u32,
    pub supprimes: u32,
    /// Copies créées lors de conflits (chemins relatifs).
    pub conflits: Vec<String>,
    /// Le cloud n'avait pas changé depuis la dernière synchronisation de cet appareil :
    /// sa liste de fichiers n'a pas été relue.
    pub rapide: bool,
    /// Dernier appareil à avoir modifié le cloud (vide si inconnu), son identifiant et
    /// l'heure (secondes Unix, horloge de cet appareil-là).
    pub dernier_appareil: String,
    pub dernier_appareil_id: String,
    pub derniere_date: i64,
}

/// Synchronise `dossier_local` (le dossier des romans) avec `dossier_distant` sur le serveur
/// (`nextcloud` : adresse d'un Nextcloud ; sinon adresse WebDAV complète).
/// `horodatage` sert à nommer les copies de conflit (« 2026-12-15 17h20 »).
/// `appareil_id` et `appareil_nom` identifient cet appareil dans le fichier « dernière
/// synchronisation » du cloud ; `complete` force la relecture de toute la liste du cloud.
#[allow(clippy::too_many_arguments)]
pub fn synchroniser_nextcloud(
    dossier_local: String,
    adresse: String,
    utilisateur: String,
    mot_de_passe: String,
    dossier_distant: String,
    horodatage: String,
    nextcloud: bool,
    appareil_id: String,
    appareil_nom: String,
    complete: bool,
) -> Result<RapportSynchro, String> {
    FAITS.store(0, Ordering::Relaxed);
    TOTAL.store(0, Ordering::Relaxed);
    let w = serveur(nextcloud, &adresse, &utilisateur, &mot_de_passe, &dossier_distant)?;
    let suivi = |faits: usize, total: usize| {
        FAITS.store(faits as u32, Ordering::Relaxed);
        TOTAL.store(total as u32, Ordering::Relaxed);
    };
    let appareil = synchro::Appareil { id: appareil_id, nom: appareil_nom };
    let r = synchro::synchroniser_suivi(Path::new(&dossier_local), &w, &horodatage, &appareil, complete, &suivi)
        .map_err(|e| e.to_string())?;
    let p = r.marqueur.clone().unwrap_or_default();
    Ok(RapportSynchro {
        rapide: r.rapide,
        dernier_appareil: p.appareil,
        dernier_appareil_id: p.appareil_id,
        derniere_date: p.date,
        envoyes: r.envoyes.len() as u32,
        recus: r.recus.len() as u32,
        supprimes: (r.supprimes_local.len() + r.supprimes_distant.len()) as u32,
        conflits: r.conflits,
    })
}

/// Vérifie l'accès au serveur (et crée le dossier distant s'il n'existe pas).
/// Renvoie le nombre de fichiers déjà présents.
pub fn tester_nextcloud(
    adresse: String,
    utilisateur: String,
    mot_de_passe: String,
    dossier_distant: String,
    nextcloud: bool,
) -> Result<u32, String> {
    let w = serveur(nextcloud, &adresse, &utilisateur, &mot_de_passe, &dossier_distant)?;
    w.tester().map(|n| n as u32).map_err(|e| e.to_string())
}
