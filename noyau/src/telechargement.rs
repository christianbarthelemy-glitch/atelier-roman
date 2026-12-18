//! Téléchargement des modèles de dictée hors ligne (Whisper).
//!
//! Les modèles sont publiés par le projet sherpa-onnx sous forme d'archives
//! `.tar.bz2`. On les lit au fil du téléchargement (sans tout garder en
//! mémoire) et on n'extrait que les fichiers utiles : un modèle « small »
//! fait 640 Mo à télécharger mais 360 Mo une fois installé.

use crate::{Erreur, Resultat};
use std::fs;
use std::io::{self, Read, Write};
use std::path::Path;
use std::time::{Duration, Instant};

/// Avancement : octets reçus, taille totale (0 si inconnue). Renvoyer `false` annule.
pub type Progression<'a> = &'a mut dyn FnMut(u64, u64) -> bool;

fn agent() -> ureq::Agent {
    #[allow(deprecated)]
    let _ = rustls::crypto::ring::default_provider().install_default();
    ureq::Agent::config_builder()
        .timeout_connect(Some(Duration::from_secs(30)))
        .timeout_recv_body(None)
        .build()
        .into()
}

/// Lecteur qui compte les octets reçus et signale l'avancement (au plus 10 fois par seconde).
struct Compteur<'a, R> {
    interieur: R,
    recus: u64,
    total: u64,
    dernier: Instant,
    progression: Progression<'a>,
}

impl<R: Read> Read for Compteur<'_, R> {
    fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
        let n = self.interieur.read(buf)?;
        self.recus += n as u64;
        if n == 0 || self.dernier.elapsed() >= Duration::from_millis(100) {
            self.dernier = Instant::now();
            if !(self.progression)(self.recus, self.total) {
                return Err(io::Error::other("téléchargement annulé"));
            }
        }
        Ok(n)
    }
}

fn ouvrir(url: &str) -> Resultat<(impl Read, u64)> {
    let reponse = agent().get(url).call().map_err(|e| Erreur::Autre(format!("téléchargement impossible : {e}")))?;
    let total = reponse
        .headers()
        .get("content-length")
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.parse().ok())
        .unwrap_or(0);
    Ok((reponse.into_body().into_reader(), total))
}

/// Remplace `dossier` par le contenu de `provisoire`, seulement une fois tout reçu.
fn mettre_en_place(provisoire: &Path, dossier: &Path) -> Resultat<()> {
    if dossier.exists() {
        fs::remove_dir_all(dossier)?;
    }
    fs::rename(provisoire, dossier)?;
    Ok(())
}

/// Télécharge l'archive `.tar.bz2` située à `url` et place dans `dossier` les fichiers
/// dont le nom (sans les dossiers) est accepté par `garder`. Renvoie les noms extraits.
pub fn installer_archive(url: &str, dossier: &Path, garder: &dyn Fn(&str) -> bool, progression: Progression) -> Resultat<Vec<String>> {
    let (corps, total) = ouvrir(url)?;
    let compteur = Compteur { interieur: corps, recus: 0, total, dernier: Instant::now(), progression };
    extraire(compteur, dossier, garder, false)
}

/// Comme `installer_archive`, mais garde tous les fichiers et leurs sous-dossiers (sans le
/// dossier de tête de l'archive) : pour les voix, qui ont besoin de `espeak-ng-data/`.
pub fn installer_archive_complete(url: &str, dossier: &Path, progression: Progression) -> Resultat<Vec<String>> {
    let (corps, total) = ouvrir(url)?;
    let compteur = Compteur { interieur: corps, recus: 0, total, dernier: Instant::now(), progression };
    extraire(compteur, dossier, &|_| true, true)
}

fn extraire(source: impl Read, dossier: &Path, garder: &dyn Fn(&str) -> bool, arborescence: bool) -> Resultat<Vec<String>> {
    let provisoire = dossier.with_extension("partiel");
    if provisoire.exists() {
        fs::remove_dir_all(&provisoire)?;
    }
    fs::create_dir_all(&provisoire)?;
    let resultat = (|| -> Resultat<Vec<String>> {
        let mut archive = tar::Archive::new(bzip2::read::MultiBzDecoder::new(source));
        let mut extraits = Vec::new();
        for entree in archive.entries()? {
            let mut entree = entree?;
            if !entree.header().entry_type().is_file() {
                continue;
            }
            let chemin = entree.path()?.into_owned();
            let Some(nom) = chemin.file_name().and_then(|n| n.to_str()).map(str::to_string) else { continue };
            if !garder(&nom) {
                // Il faut quand même lire l'entrée pour avancer dans l'archive.
                io::copy(&mut entree, &mut io::sink())?;
                continue;
            }
            let cible = if arborescence {
                // Sans le dossier de tête, et sans rien qui sorte du dossier.
                let parties: Vec<_> = chemin.components().skip(1).collect();
                if parties.is_empty() || parties.iter().any(|c| !matches!(c, std::path::Component::Normal(_))) {
                    io::copy(&mut entree, &mut io::sink())?;
                    continue;
                }
                let rel: std::path::PathBuf = parties.iter().collect();
                let c = provisoire.join(rel);
                if let Some(parent) = c.parent() {
                    fs::create_dir_all(parent)?;
                }
                c
            } else {
                provisoire.join(&nom)
            };
            let mut sortie = fs::File::create(cible)?;
            io::copy(&mut entree, &mut sortie)?;
            sortie.flush()?;
            extraits.push(nom);
        }
        if extraits.is_empty() {
            return Err(Erreur::Autre("l'archive ne contient pas les fichiers attendus".into()));
        }
        Ok(extraits)
    })();
    match resultat {
        Ok(extraits) => {
            mettre_en_place(&provisoire, dossier)?;
            Ok(extraits)
        }
        Err(e) => {
            let _ = fs::remove_dir_all(&provisoire);
            Err(e)
        }
    }
}

/// Télécharge un fichier seul vers `destination` (écrit d'abord à côté, puis renommé).
pub fn telecharger_fichier(url: &str, destination: &Path, progression: Progression) -> Resultat<()> {
    let (corps, total) = ouvrir(url)?;
    let mut compteur = Compteur { interieur: corps, recus: 0, total, dernier: Instant::now(), progression };
    if let Some(parent) = destination.parent() {
        fs::create_dir_all(parent)?;
    }
    let provisoire = destination.with_extension("partiel");
    let resultat = (|| -> Resultat<()> {
        let mut sortie = fs::File::create(&provisoire)?;
        io::copy(&mut compteur, &mut sortie)?;
        sortie.flush()?;
        Ok(())
    })();
    match resultat {
        Ok(()) => {
            fs::rename(&provisoire, destination)?;
            Ok(())
        }
        Err(e) => {
            let _ = fs::remove_file(&provisoire);
            Err(e)
        }
    }
}

/// Télécharge un gros fichier (modèle d'IA de plusieurs Go) vers `destination`.
/// Un téléchargement interrompu reprend où il s'était arrêté : les octets déjà
/// reçus sont gardés dans `<destination>.partiel`.
pub fn telecharger_avec_reprise(url: &str, destination: &Path, progression: Progression) -> Resultat<()> {
    if let Some(parent) = destination.parent() {
        fs::create_dir_all(parent)?;
    }
    let mut provisoire = destination.as_os_str().to_owned();
    provisoire.push(".partiel");
    let provisoire = std::path::PathBuf::from(provisoire);
    let deja = fs::metadata(&provisoire).map(|m| m.len()).unwrap_or(0);
    let mut requete = agent().get(url);
    if deja > 0 {
        requete = requete.header("Range", &format!("bytes={deja}-"));
    }
    let reponse = requete.call().map_err(|e| Erreur::Autre(format!("téléchargement impossible : {e}")))?;
    let reprise = deja > 0 && reponse.status().as_u16() == 206;
    let longueur: u64 = reponse
        .headers()
        .get("content-length")
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.parse().ok())
        .unwrap_or(0);
    let depart = if reprise { deja } else { 0 };
    let total = if longueur > 0 { depart + longueur } else { 0 };
    let mut compteur = Compteur { interieur: reponse.into_body().into_reader(), recus: depart, total, dernier: Instant::now(), progression };
    let mut sortie = if reprise {
        fs::OpenOptions::new().append(true).open(&provisoire)?
    } else {
        fs::File::create(&provisoire)?
    };
    io::copy(&mut compteur, &mut sortie)?;
    sortie.flush()?;
    drop(sortie);
    if total > 0 && fs::metadata(&provisoire)?.len() != total {
        return Err(Erreur::Autre("téléchargement incomplet : relancez-le pour le reprendre".into()));
    }
    fs::rename(&provisoire, destination)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn extrait_seulement_les_fichiers_voulus() {
        // Petite archive tar.bz2 fabriquée en mémoire.
        let mut tar = tar::Builder::new(Vec::new());
        for (nom, contenu) in [("modele/small-encoder.int8.onnx", "E"), ("modele/small-encoder.onnx", "gros"), ("modele/small-tokens.txt", "T")] {
            let mut h = tar::Header::new_gnu();
            h.set_size(contenu.len() as u64);
            h.set_mode(0o644);
            h.set_cksum();
            tar.append_data(&mut h, nom, contenu.as_bytes()).unwrap();
        }
        let brut = tar.into_inner().unwrap();
        let mut bz = bzip2::write::BzEncoder::new(Vec::new(), bzip2::Compression::fast());
        bz.write_all(&brut).unwrap();
        let archive = bz.finish().unwrap();

        let tmp = tempfile::tempdir().unwrap();
        let dossier = tmp.path().join("small");
        let garder = |n: &str| n.ends_with(".int8.onnx") || n.ends_with("tokens.txt");
        let mut extraits = extraire(&archive[..], &dossier, &garder, false).unwrap();
        extraits.sort();
        assert_eq!(extraits, vec!["small-encoder.int8.onnx", "small-tokens.txt"]);
        assert_eq!(fs::read_to_string(dossier.join("small-tokens.txt")).unwrap(), "T");
        assert!(!dossier.join("small-encoder.onnx").exists());
        assert!(!tmp.path().join("small.partiel").exists());
    }
}
