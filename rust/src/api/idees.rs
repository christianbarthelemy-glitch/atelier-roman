//! Boîte à idées et relations entre fiches, exposées à l'interface.

use atelier_noyau as noyau;
use std::path::Path;

pub struct IdeeInfo {
    pub chemin: String,
    pub titre: String,
    pub etiquettes: Vec<String>,
    pub cree: String,
    pub texte: String,
}

pub fn lister_idees(racine: String) -> Result<Vec<IdeeInfo>, String> {
    Ok(noyau::idees::lister_idees(Path::new(&racine))
        .map_err(|e| e.to_string())?
        .into_iter()
        .map(|i| IdeeInfo { chemin: i.chemin, titre: i.titre, etiquettes: i.etiquettes, cree: i.cree, texte: i.texte })
        .collect())
}

pub fn creer_idee(racine: String, titre: String, texte: String, etiquettes: Vec<String>, cree: String) -> Result<String, String> {
    noyau::idees::creer_idee(Path::new(&racine), &titre, &texte, &etiquettes, &cree).map_err(|e| e.to_string())
}

pub struct RelationInfo {
    pub de: String,
    pub vers: String,
    pub nature: String,
    pub note: String,
}

/// Toutes les relations entre fiches du roman (dans le sens où elles sont écrites).
pub fn lister_relations(dossier: String, modeles_appli: Option<String>) -> Result<Vec<RelationInfo>, String> {
    let p = noyau::ouvrir_projet_avec_modeles(Path::new(&dossier), modeles_appli.as_deref().map(Path::new))
        .map_err(|e| e.to_string())?;
    Ok(noyau::relations::lister_relations(&p)
        .map_err(|e| e.to_string())?
        .into_iter()
        .map(|r| RelationInfo { de: r.de, vers: r.vers, nature: r.nature, note: r.note })
        .collect())
}
