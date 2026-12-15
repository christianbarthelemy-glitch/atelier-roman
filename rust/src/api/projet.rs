//! Fonctions du cœur (`atelier-noyau`) exposées à l'interface Flutter.
//! Les champs libres (en-têtes YAML, modèles de fiches) passent en JSON.

use atelier_noyau as noyau;
use std::path::Path;

#[flutter_rust_bridge::frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

pub struct SceneInfo {
    pub chemin: String,
    pub titre: String,
    pub statut: Option<String>,
    pub mots: u32,
}

pub struct ChapitreInfo {
    pub chemin: String,
    pub titre: String,
    pub scenes: Vec<SceneInfo>,
}

pub struct FicheInfo {
    pub chemin: String,
    pub nom: String,
}

pub struct TypeFicheInfo {
    pub id: String,
    /// Modèle de la fiche (schéma JSON), sérialisé.
    pub modele_json: String,
    pub fiches: Vec<FicheInfo>,
}

pub struct ProjetInfo {
    pub racine: String,
    pub titre: String,
    pub chapitres: Vec<ChapitreInfo>,
    pub types_fiches: Vec<TypeFicheInfo>,
}

pub struct DocumentInfo {
    /// En-tête YAML, sérialisé en objet JSON.
    pub meta_json: String,
    pub corps: String,
}

fn texte_erreur(e: noyau::Erreur) -> String {
    e.to_string()
}

fn convertir(p: noyau::Projet) -> ProjetInfo {
    ProjetInfo {
        racine: p.racine,
        titre: p.infos.titre,
        chapitres: p
            .chapitres
            .into_iter()
            .map(|c| ChapitreInfo {
                chemin: c.chemin,
                titre: c.titre,
                scenes: c
                    .scenes
                    .into_iter()
                    .map(|s| SceneInfo { chemin: s.chemin, titre: s.titre, statut: s.statut, mots: s.mots as u32 })
                    .collect(),
            })
            .collect(),
        types_fiches: p
            .types_fiches
            .into_iter()
            .map(|t| TypeFicheInfo {
                id: t.id,
                modele_json: t.modele.to_string(),
                fiches: t.fiches.into_iter().map(|f| FicheInfo { chemin: f.chemin, nom: f.nom }).collect(),
            })
            .collect(),
    }
}

pub fn creer_projet(dossier: String, titre: String) -> Result<ProjetInfo, String> {
    noyau::creer_projet(Path::new(&dossier), &titre).map(convertir).map_err(texte_erreur)
}

pub fn ouvrir_projet(dossier: String) -> Result<ProjetInfo, String> {
    noyau::ouvrir_projet(Path::new(&dossier)).map(convertir).map_err(texte_erreur)
}

pub struct ProjetResume {
    pub racine: String,
    pub titre: String,
}

/// Projets rangés dans un dossier (sur Android : le dossier de l'application).
pub fn lister_projets(dossier: String) -> Result<Vec<ProjetResume>, String> {
    let dossier = Path::new(&dossier);
    if !dossier.exists() {
        return Ok(vec![]);
    }
    let mut v = vec![];
    for e in std::fs::read_dir(dossier).map_err(|e| e.to_string())? {
        let chemin = e.map_err(|e| e.to_string())?.path();
        if let Ok(p) = noyau::ouvrir_projet(&chemin) {
            v.push(ProjetResume { racine: p.racine, titre: p.infos.titre });
        }
    }
    v.sort_by(|a, b| a.titre.to_lowercase().cmp(&b.titre.to_lowercase()));
    Ok(v)
}

pub fn lire_document(racine: String, chemin: String) -> Result<DocumentInfo, String> {
    let d = noyau::lire_document(Path::new(&racine), &chemin).map_err(texte_erreur)?;
    Ok(DocumentInfo { meta_json: serde_json::Value::Object(d.meta).to_string(), corps: d.corps })
}

pub fn ecrire_document(racine: String, chemin: String, meta_json: String, corps: String) -> Result<(), String> {
    let meta = match serde_json::from_str::<serde_json::Value>(&meta_json).map_err(|e| e.to_string())? {
        serde_json::Value::Object(m) => m,
        _ => return Err("l'en-tête doit être un objet JSON".into()),
    };
    noyau::ecrire_document(Path::new(&racine), &chemin, &noyau::Document { meta, corps }).map_err(texte_erreur)
}

pub fn creer_chapitre(racine: String, titre: String) -> Result<String, String> {
    noyau::creer_chapitre(Path::new(&racine), &titre).map_err(texte_erreur)
}

pub fn creer_scene(racine: String, chapitre: String, titre: String) -> Result<String, String> {
    noyau::creer_scene(Path::new(&racine), &chapitre, &titre).map_err(texte_erreur)
}

pub fn creer_fiche(racine: String, type_fiche: String, nom: String) -> Result<String, String> {
    noyau::creer_fiche(Path::new(&racine), &type_fiche, &nom).map_err(texte_erreur)
}

pub fn importer_media(racine: String, source: String) -> Result<String, String> {
    noyau::importer_media(Path::new(&racine), Path::new(&source)).map_err(texte_erreur)
}

/// Octets d'une image du projet (chemin vérifié : il ne peut pas sortir du projet).
pub fn lire_media(racine: String, chemin: String) -> Result<Vec<u8>, String> {
    let complet = noyau::resoudre(Path::new(&racine), &chemin).map_err(texte_erreur)?;
    std::fs::read(complet).map_err(|e| e.to_string())
}
