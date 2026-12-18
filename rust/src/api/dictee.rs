//! Installation des modèles de dictée hors ligne (Whisper + détection de la voix).
//! La reconnaissance elle-même est faite côté Dart par sherpa-onnx.

use crate::frb_generated::StreamSink;
use atelier_noyau::telechargement;
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};

static ANNULER: AtomicBool = AtomicBool::new(false);

/// Avancement d'une installation. `etape` : 0 = modèle Whisper, 1 = détecteur de voix.
pub struct AvancementInstallation {
    pub etape: u8,
    pub recus: u64,
    pub total: u64,
    /// Message d'erreur : l'installation a échoué (c'est alors le dernier envoi).
    pub erreur: Option<String>,
}

/// Télécharge l'archive du modèle (`url_modele`, .tar.bz2) et le détecteur de voix (`url_vad`)
/// dans `dossier`. Seuls les fichiers « int8 » et la liste des jetons sont gardés.
pub fn installer_modele_dictee(
    url_modele: String,
    url_vad: String,
    dossier: String,
    avancement: StreamSink<AvancementInstallation>,
) -> Result<(), String> {
    ANNULER.store(false, Ordering::SeqCst);
    let dossier = Path::new(&dossier);
    let signaler = |etape: u8| {
        let avancement = &avancement;
        move |recus: u64, total: u64| {
            let _ = avancement.add(AvancementInstallation { etape, recus, total, erreur: None });
            !ANNULER.load(Ordering::SeqCst)
        }
    };
    let garder = |nom: &str| nom.ends_with(".int8.onnx") || nom.ends_with("tokens.txt");
    let resultat = telechargement::installer_archive(&url_modele, dossier, &garder, &mut signaler(0))
        .and_then(|_| telechargement::telecharger_fichier(&url_vad, &dossier.join("silero_vad.onnx"), &mut signaler(1)));
    // L'erreur passe par le flux, pour que l'écran qui suit l'avancement la reçoive.
    if let Err(e) = resultat {
        let _ = avancement.add(AvancementInstallation { etape: 0, recus: 0, total: 0, erreur: Some(e.to_string()) });
    }
    Ok(())
}

/// Télécharge une voix de lecture (archive .tar.bz2 complète : modèle, jetons, espeak-ng-data).
pub fn installer_voix(url: String, dossier: String, avancement: StreamSink<AvancementInstallation>) -> Result<(), String> {
    ANNULER.store(false, Ordering::SeqCst);
    let mut signaler = |recus: u64, total: u64| {
        let _ = avancement.add(AvancementInstallation { etape: 0, recus, total, erreur: None });
        !ANNULER.load(Ordering::SeqCst)
    };
    if let Err(e) = telechargement::installer_archive_complete(&url, Path::new(&dossier), &mut signaler) {
        let _ = avancement.add(AvancementInstallation { etape: 0, recus: 0, total: 0, erreur: Some(e.to_string()) });
    }
    Ok(())
}

/// Interrompt l'installation en cours (les fichiers partiels sont supprimés).
#[flutter_rust_bridge::frb(sync)]
pub fn annuler_installation_dictee() {
    ANNULER.store(true, Ordering::SeqCst);
}
