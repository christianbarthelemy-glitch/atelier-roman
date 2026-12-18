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

/// En-tête d'un fichier GGUF, lu sans charger le modèle.
pub struct InfosGguf {
    /// Famille du modèle (`general.architecture`), « clip » pour une projection d'images.
    pub architecture: String,
    pub nom: String,
    /// Nombre de morceaux (`split.count`) : 1 pour un fichier entier.
    pub morceaux: u32,
    /// Type de projection d'images (`clip.projector_type`), vide sinon.
    pub projection: String,
}

/// Lit l'en-tête d'un fichier GGUF (familles, nom, découpage) sans le charger.
pub fn infos_gguf(chemin: String) -> Result<InfosGguf, String> {
    lire_en_tete_gguf(Path::new(&chemin)).map_err(|e| format!("en-tête GGUF illisible : {e}"))
}

fn lire_en_tete_gguf(chemin: &Path) -> std::io::Result<InfosGguf> {
    use std::io::{BufReader, Error, ErrorKind, Read};
    let mut f = BufReader::new(std::fs::File::open(chemin)?);
    fn u32_(f: &mut impl Read) -> std::io::Result<u32> {
        let mut b = [0u8; 4];
        f.read_exact(&mut b)?;
        Ok(u32::from_le_bytes(b))
    }
    fn u64_(f: &mut impl Read) -> std::io::Result<u64> {
        let mut b = [0u8; 8];
        f.read_exact(&mut b)?;
        Ok(u64::from_le_bytes(b))
    }
    fn chaine(f: &mut impl Read) -> std::io::Result<String> {
        let n = u64_(f)?;
        if n > 1 << 24 {
            return Err(Error::new(ErrorKind::InvalidData, "chaîne trop longue"));
        }
        let mut b = vec![0u8; n as usize];
        f.read_exact(&mut b)?;
        Ok(String::from_utf8_lossy(&b).into_owned())
    }
    fn sauter(f: &mut impl Read, n: u64) -> std::io::Result<()> {
        std::io::copy(&mut f.take(n), &mut std::io::sink()).map(|_| ())
    }
    // Valeur d'un type donné : renvoie le texte (chaîne) ou l'entier, sinon la saute.
    fn valeur(f: &mut impl Read, t: u32) -> std::io::Result<(Option<String>, Option<u64>)> {
        Ok(match t {
            0 | 1 | 7 => {
                let mut b = [0u8; 1];
                f.read_exact(&mut b)?;
                (None, Some(b[0] as u64))
            }
            2 | 3 => {
                let mut b = [0u8; 2];
                f.read_exact(&mut b)?;
                (None, Some(u16::from_le_bytes(b) as u64))
            }
            4 | 5 | 6 => (None, Some(u32_(f)? as u64)),
            8 => (Some(chaine(f)?), None),
            9 => {
                let te = u32_(f)?;
                let n = u64_(f)?;
                for _ in 0..n {
                    valeur(f, te)?;
                }
                (None, None)
            }
            10 | 11 | 12 => (None, Some(u64_(f)?)),
            _ => return Err(Error::new(ErrorKind::InvalidData, format!("type de valeur inconnu {t}"))),
        })
    }
    let mut magie = [0u8; 4];
    f.read_exact(&mut magie)?;
    if &magie != b"GGUF" {
        return Err(Error::new(ErrorKind::InvalidData, "ce n'est pas un fichier GGUF"));
    }
    let version = u32_(&mut f)?;
    if version < 2 {
        return Err(Error::new(ErrorKind::InvalidData, "version GGUF trop ancienne"));
    }
    let _tenseurs = u64_(&mut f)?;
    let paires = u64_(&mut f)?;
    let mut infos = InfosGguf { architecture: String::new(), nom: String::new(), morceaux: 1, projection: String::new() };
    for _ in 0..paires {
        let cle = chaine(&mut f)?;
        let t = u32_(&mut f)?;
        // Les grands tableaux (vocabulaire) sont sautés sans être lus un à un quand c'est possible.
        if t == 9 {
            let te = u32_(&mut f)?;
            let n = u64_(&mut f)?;
            let largeur = match te {
                0 | 1 | 7 => Some(1),
                2 | 3 => Some(2),
                4 | 5 | 6 => Some(4),
                10 | 11 | 12 => Some(8),
                _ => None,
            };
            match largeur {
                Some(l) => sauter(&mut f, n * l)?,
                None => {
                    for _ in 0..n {
                        valeur(&mut f, te)?;
                    }
                }
            }
            continue;
        }
        let (texte, entier) = valeur(&mut f, t)?;
        match cle.as_str() {
            "general.architecture" => infos.architecture = texte.unwrap_or_default(),
            "general.name" => infos.nom = texte.unwrap_or_default(),
            "split.count" => infos.morceaux = entier.unwrap_or(1) as u32,
            "clip.projector_type" | "clip.vision.projector_type" if infos.projection.is_empty() => {
                infos.projection = texte.unwrap_or_default()
            }
            _ => {}
        }
    }
    Ok(infos)
}

/// Types de projection d'images (fichiers « mmproj ») que cette version sait lire.
pub fn projections_prises_en_charge() -> Vec<String> {
    include_str!("../../projections.txt").lines().map(str::trim).filter(|l| !l.is_empty() && !l.starts_with('#')).map(String::from).collect()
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


#[cfg(test)]
mod tests {
    use super::*;

    fn chaine(b: &mut Vec<u8>, s: &str) {
        b.extend((s.len() as u64).to_le_bytes());
        b.extend(s.as_bytes());
    }

    #[test]
    fn en_tete_gguf() {
        let mut b = b"GGUF".to_vec();
        b.extend(3u32.to_le_bytes());
        b.extend(0u64.to_le_bytes()); // tenseurs
        b.extend(5u64.to_le_bytes()); // paires
        chaine(&mut b, "general.architecture");
        b.extend(8u32.to_le_bytes());
        chaine(&mut b, "qwen4moe");
        chaine(&mut b, "tokenizer.ggml.tokens"); // tableau de chaînes
        b.extend(9u32.to_le_bytes());
        b.extend(8u32.to_le_bytes());
        b.extend(2u64.to_le_bytes());
        chaine(&mut b, "a");
        chaine(&mut b, "bc");
        chaine(&mut b, "tokenizer.ggml.scores"); // tableau de f32
        b.extend(9u32.to_le_bytes());
        b.extend(6u32.to_le_bytes());
        b.extend(2u64.to_le_bytes());
        b.extend([0u8; 8]);
        chaine(&mut b, "split.count");
        b.extend(2u32.to_le_bytes()); // u16
        b.extend(2u16.to_le_bytes());
        chaine(&mut b, "general.name");
        b.extend(8u32.to_le_bytes());
        chaine(&mut b, "Essai");
        let f = std::env::temp_dir().join("graphiarium-essai.gguf");
        std::fs::write(&f, &b).unwrap();
        let i = infos_gguf(f.to_string_lossy().into_owned()).unwrap();
        assert_eq!(i.architecture, "qwen4moe");
        assert_eq!(i.nom, "Essai");
        assert_eq!(i.morceaux, 2);
        std::fs::write(&f, b"PASGGUF").unwrap();
        assert!(infos_gguf(f.to_string_lossy().into_owned()).is_err());
    }
}
