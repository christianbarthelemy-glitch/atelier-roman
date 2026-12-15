//! Synchronisation du dossier des romans avec Nextcloud (WebDAV).

use atelier_noyau::{synchro, webdav::WebDav};
use std::path::Path;

pub struct RapportSynchro {
    pub envoyes: u32,
    pub recus: u32,
    pub supprimes: u32,
    /// Copies créées lors de conflits (chemins relatifs).
    pub conflits: Vec<String>,
}

/// Synchronise `dossier_local` (le dossier des romans) avec `dossier_distant` sur le serveur.
/// `horodatage` sert à nommer les copies de conflit (« 2026-12-15 17h20 »).
pub fn synchroniser_nextcloud(
    dossier_local: String,
    adresse: String,
    utilisateur: String,
    mot_de_passe: String,
    dossier_distant: String,
    horodatage: String,
) -> Result<RapportSynchro, String> {
    let w = WebDav::nouveau(&adresse, &utilisateur, &mot_de_passe, &dossier_distant).map_err(|e| e.to_string())?;
    let r = synchro::synchroniser(Path::new(&dossier_local), &w, &horodatage).map_err(|e| e.to_string())?;
    Ok(RapportSynchro {
        envoyes: r.envoyes.len() as u32,
        recus: r.recus.len() as u32,
        supprimes: (r.supprimes_local.len() + r.supprimes_distant.len()) as u32,
        conflits: r.conflits,
    })
}

/// Vérifie l'accès au serveur (et crée le dossier distant s'il n'existe pas).
/// Renvoie le nombre de fichiers déjà présents.
pub fn tester_nextcloud(adresse: String, utilisateur: String, mot_de_passe: String, dossier_distant: String) -> Result<u32, String> {
    let w = WebDav::nouveau(&adresse, &utilisateur, &mot_de_passe, &dossier_distant).map_err(|e| e.to_string())?;
    w.tester().map(|n| n as u32).map_err(|e| e.to_string())
}
