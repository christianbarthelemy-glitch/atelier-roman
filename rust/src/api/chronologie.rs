//! Chronologie du récit, exposée à l'interface.

use atelier_noyau as noyau;
use std::path::Path;

pub struct EvenementInfo {
    pub chemin: String,
    /// `evenement`, `scene` ou `fiche`.
    pub genre: String,
    pub titre: String,
    pub date: String,
    pub fin: Option<String>,
    pub fiches: Vec<String>,
    pub detail: String,
    pub resume: String,
}

/// Éléments datés du roman, dans l'ordre de l'histoire.
pub fn lister_chronologie(dossier: String, modeles_appli: Option<String>) -> Result<Vec<EvenementInfo>, String> {
    let p = noyau::ouvrir_projet_avec_modeles(Path::new(&dossier), modeles_appli.as_deref().map(Path::new))
        .map_err(|e| e.to_string())?;
    Ok(noyau::chronologie::lister_chronologie(&p)
        .map_err(|e| e.to_string())?
        .into_iter()
        .map(|e| EvenementInfo {
            chemin: e.chemin,
            genre: e.genre,
            titre: e.titre,
            date: e.date,
            fin: e.fin,
            fiches: e.fiches,
            detail: e.detail,
            resume: e.resume,
        })
        .collect())
}

pub fn creer_evenement(racine: String, titre: String, date: String) -> Result<String, String> {
    noyau::chronologie::creer_evenement(Path::new(&racine), &titre, &date).map_err(|e| e.to_string())
}

/// Clé de tri d'une date libre (pour ranger côté interface).
#[flutter_rust_bridge::frb(sync)]
pub fn comparer_dates(a: String, b: String) -> i32 {
    noyau::chronologie::comparer_dates(&a, &b) as i32
}
