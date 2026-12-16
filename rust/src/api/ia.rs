//! IA locale : modèles de langage au format GGUF exécutés par llama.cpp, sur
//! l'appareil, sans Internet. Un fil dédié possède le modèle chargé ; les
//! demandes lui sont envoyées par un canal, le texte revient au fil de l'eau.

use crate::frb_generated::StreamSink;
use crate::ia_moteur::{travailleur, Tache, ANNULER};
use atelier_noyau::telechargement;
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::channel;
static ANNULER_TELECHARGEMENT: AtomicBool = AtomicBool::new(false);

/// Mémoire et processeur de l'appareil, pour juger si un modèle peut tourner.
pub struct InfosMateriel {
    /// Mémoire vive totale, en octets.
    pub ram_totale: u64,
    /// Mémoire vive disponible maintenant, en octets.
    pub ram_disponible: u64,
    pub coeurs: u32,
}

pub fn infos_materiel() -> InfosMateriel {
    let (ram_totale, ram_disponible) = match sysinfo::System::new() {
        Ok(mut s) => {
            s.refresh_memory();
            (s.total_memory(), s.available_memory())
        }
        Err(_) => (0, 0),
    };
    InfosMateriel {
        ram_totale,
        ram_disponible,
        coeurs: std::thread::available_parallelism().map(|n| n.get() as u32).unwrap_or(4),
    }
}

/// Familles de modèles (« architectures ») que cette version de llama.cpp sait exécuter.
pub fn architectures_prises_en_charge() -> Vec<String> {
    include_str!("../../architectures.txt").lines().map(str::trim).filter(|l| !l.is_empty() && !l.starts_with('#')).map(String::from).collect()
}

/// Ce qu'on sait du modèle chargé.
pub struct InfosModele {
    pub nom: String,
    pub architecture: String,
    /// Contexte maximal prévu par le modèle (en jetons).
    pub contexte_entrainement: u32,
    /// Contexte utilisé (en jetons).
    pub contexte: u32,
    /// Le modèle sait lire des images (fichier de projection chargé).
    pub vision: bool,
}

/// Un message de la conversation : rôle « system », « user » ou « assistant ».
pub struct MessageIa {
    pub role: String,
    pub contenu: String,
}

/// Morceau de réponse. Le dernier envoi a `fini = true` (avec `erreur` en cas d'échec).
pub struct FragmentIa {
    pub texte: String,
    pub fini: bool,
    pub erreur: Option<String>,
    /// Jetons de la consigne (envoyé avec le premier fragment, 0 sinon).
    pub jetons_consigne: u32,
}

// ------------------------------------------------------------------ API

/// Charge un modèle GGUF (et sa projection d'images « mmproj » s'il y en a une).
/// `contexte` : mémoire de lecture, en jetons (4096, 8192…).
pub fn charger_modele_ia(modele: String, projection: Option<String>, contexte: u32) -> Result<InfosModele, String> {
    let (tx, rx) = channel();
    travailleur()
        .lock()
        .map_err(|e| e.to_string())?
        .send(Tache::Charger { modele, projection, contexte, reponse: tx })
        .map_err(|e| e.to_string())?;
    rx.recv().map_err(|e| e.to_string())?
}

/// Libère la mémoire occupée par le modèle.
pub fn decharger_modele_ia() {
    if let Ok(t) = travailleur().lock() {
        let _ = t.send(Tache::Decharger);
    }
}

/// Lance une génération ; la réponse arrive par morceaux dans `sortie`.
pub fn generer_ia(
    messages: Vec<MessageIa>,
    image: Option<String>,
    max_jetons: u32,
    temperature: f32,
    sortie: StreamSink<FragmentIa>,
) -> Result<(), String> {
    travailleur()
        .lock()
        .map_err(|e| e.to_string())?
        .send(Tache::Generer { messages, image, max_jetons, temperature, sortie })
        .map_err(|e| e.to_string())
}

/// Arrête la génération en cours.
pub fn annuler_ia() {
    ANNULER.store(true, Ordering::SeqCst);
}

/// Avancement du téléchargement d'un modèle.
pub struct AvancementModele {
    /// Fichier en cours (0 = modèle, 1 = projection d'images).
    pub fichier: u8,
    pub recus: u64,
    pub total: u64,
    pub fini: bool,
    pub erreur: Option<String>,
}

/// Télécharge le modèle (et sa projection d'images). Reprend un téléchargement interrompu.
pub fn telecharger_modele_ia(
    url_modele: String,
    destination: String,
    url_projection: Option<String>,
    destination_projection: Option<String>,
    avancement: StreamSink<AvancementModele>,
) -> Result<(), String> {
    ANNULER_TELECHARGEMENT.store(false, Ordering::SeqCst);
    let signaler = |fichier: u8| {
        let avancement = &avancement;
        move |recus: u64, total: u64| {
            let _ = avancement.add(AvancementModele { fichier, recus, total, fini: false, erreur: None });
            !ANNULER_TELECHARGEMENT.load(Ordering::SeqCst)
        }
    };
    let mut resultat = if Path::new(&destination).exists() {
        Ok(())
    } else {
        telechargement::telecharger_avec_reprise(&url_modele, Path::new(&destination), &mut signaler(0))
    };
    if let (Ok(()), Some(url), Some(dest)) = (&resultat, url_projection, destination_projection) {
        if !Path::new(&dest).exists() {
            resultat = telechargement::telecharger_avec_reprise(&url, Path::new(&dest), &mut signaler(1));
        }
    }
    let erreur = resultat.err().map(|e| if ANNULER_TELECHARGEMENT.load(Ordering::SeqCst) { "téléchargement interrompu".to_string() } else { e.to_string() });
    let _ = avancement.add(AvancementModele { fichier: 0, recus: 0, total: 0, fini: true, erreur });
    Ok(())
}

pub fn annuler_telechargement_ia() {
    ANNULER_TELECHARGEMENT.store(true, Ordering::SeqCst);
}

