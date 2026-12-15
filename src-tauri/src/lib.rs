//! Couche Tauri : expose le cœur (`atelier-noyau`) à l'interface.
//! Aucune logique métier ici, seulement la traduction des appels.

use atelier_noyau as noyau;
use base64::Engine;
use noyau::{Document, Projet, Resultat};
use std::path::{Path, PathBuf};

#[tauri::command]
fn creer_projet(dossier: String, titre: String) -> Resultat<Projet> {
    noyau::creer_projet(Path::new(&dossier), &titre)
}

#[tauri::command]
fn ouvrir_projet(dossier: String) -> Resultat<Projet> {
    noyau::ouvrir_projet(Path::new(&dossier))
}

#[tauri::command]
fn lire_document(racine: String, chemin: String) -> Resultat<Document> {
    noyau::lire_document(Path::new(&racine), &chemin)
}

#[tauri::command]
fn ecrire_document(racine: String, chemin: String, document: Document) -> Resultat<()> {
    noyau::ecrire_document(Path::new(&racine), &chemin, &document)
}

#[tauri::command]
fn creer_chapitre(racine: String, titre: String) -> Resultat<String> {
    noyau::creer_chapitre(Path::new(&racine), &titre)
}

#[tauri::command]
fn creer_scene(racine: String, chapitre: String, titre: String) -> Resultat<String> {
    noyau::creer_scene(Path::new(&racine), &chapitre, &titre)
}

#[tauri::command]
fn creer_fiche(racine: String, type_fiche: String, nom: String) -> Resultat<String> {
    noyau::creer_fiche(Path::new(&racine), &type_fiche, &nom)
}

#[tauri::command]
fn importer_media(racine: String, source: String) -> Resultat<String> {
    noyau::importer_media(Path::new(&racine), &PathBuf::from(source))
}

/// Renvoie une image du projet sous forme d'URL `data:`, affichable partout
/// (desktop et mobile) sans ouvrir l'accès au système de fichiers à l'interface.
#[tauri::command]
fn lire_media(racine: String, chemin: String) -> Resultat<String> {
    let complet = noyau::resoudre(Path::new(&racine), &chemin)?;
    let octets = std::fs::read(complet).map_err(noyau::Erreur::from)?;
    Ok(format!(
        "data:{};base64,{}",
        noyau::type_mime(&chemin),
        base64::engine::general_purpose::STANDARD.encode(octets)
    ))
}

/// Projet passé en argument (`atelier-roman ~/Romans/MonRoman`), pour l'ouvrir
/// directement depuis le gestionnaire de fichiers ou un raccourci.
#[tauri::command]
fn projet_au_demarrage() -> Option<String> {
    std::env::args().nth(1).filter(|a| !a.starts_with('-'))
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_opener::init())
        .plugin(tauri_plugin_dialog::init())
        .invoke_handler(tauri::generate_handler![
            creer_projet,
            ouvrir_projet,
            lire_document,
            ecrire_document,
            creer_chapitre,
            creer_scene,
            creer_fiche,
            importer_media,
            lire_media,
            projet_au_demarrage,
        ])
        .run(tauri::generate_context!())
        .expect("erreur au lancement de l'application");
}
