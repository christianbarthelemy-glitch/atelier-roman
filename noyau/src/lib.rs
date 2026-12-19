//! Cœur du format de projet : un roman est un dossier de fichiers texte.
//!
//! ```text
//! MonRoman/
//!   projet.json                 titre, langue, version du format
//!   manuscrit/
//!     01-chapitre/
//!       _chapitre.md            (optionnel) titre du chapitre en en-tête
//!       001-scene.md            Markdown + en-tête YAML
//!   fiches/<type>/<nom>.md      en-tête YAML = champs, corps = notes libres
//!   modeles/<type>.schema.json  champs de la fiche, définis par l'utilisateur
//!   chronologie/<nom>.md        événements datés (en-tête : titre, date, fin, fiches)
//!   idees/<nom>.md              boîte à idées (titre, etiquettes, cree)
//!   medias/                     images
//!   .cache/                     index local, jamais synchronisé
//! ```
//!
//! Ce module ne dépend pas de Tauri, pour rester testable et réutilisable.

pub mod chronologie;
pub mod idees;
pub mod relations;
pub mod structure;
pub mod synchro;
pub mod telechargement;
pub mod webdav;

use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};
use std::fs;
use std::io;
use std::path::{Component, Path, PathBuf};

pub const VERSION_FORMAT: u32 = 1;
pub(crate) const FICHIER_PROJET: &str = "projet.json";
pub(crate) const DOSSIER_MANUSCRIT: &str = "manuscrit";
const DOSSIER_FICHES: &str = "fiches";
const DOSSIER_MODELES: &str = "modeles";
pub(crate) const DOSSIER_MEDIAS: &str = "medias";
pub(crate) const FICHIER_CHAPITRE: &str = "_chapitre.md";

#[derive(Debug, thiserror::Error)]
pub enum Erreur {
    #[error("erreur de fichier : {0}")]
    Io(#[from] io::Error),
    #[error("JSON invalide : {0}")]
    Json(#[from] serde_json::Error),
    #[error("en-tête YAML invalide dans {fichier} : {message}")]
    Yaml { fichier: String, message: String },
    #[error("chemin refusé : {0}")]
    CheminInterdit(String),
    #[error("ce dossier n'est pas un projet (projet.json absent)")]
    PasUnProjet,
    #[error("le dossier n'est pas vide")]
    DossierNonVide,
    #[error("{0}")]
    Autre(String),
}

impl Serialize for Erreur {
    fn serialize<S: serde::Serializer>(&self, s: S) -> Result<S::Ok, S::Error> {
        s.serialize_str(&self.to_string())
    }
}

pub type Resultat<T> = Result<T, Erreur>;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct InfosProjet {
    pub titre: String,
    #[serde(default = "langue_par_defaut")]
    pub langue: String,
    #[serde(default)]
    pub format: u32,
    /// Ancien réglage du découpage (`chapitres` ou `livres`), lu pour les romans
    /// d'avant la version 0.17 ; remplacé par `niveaux`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub decoupage: Option<String>,
    /// Structure du manuscrit propre à ce roman : noms des niveaux au-dessus du
    /// chapitre (`[]` : Chapitre > Scène ; `["Tome", "Partie"]` : Tome > Partie >
    /// Chapitre > Scène). Absent : celle de l'application.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub niveaux: Option<Vec<String>>,
}

impl InfosProjet {
    /// Niveaux propres au roman, en tenant compte de l'ancien réglage `decoupage`.
    pub fn niveaux_du_roman(&self) -> Option<Vec<String>> {
        self.niveaux.clone().or_else(|| match self.decoupage.as_deref() {
            Some("livres") => Some(vec!["Livre".into()]),
            Some("chapitres") => Some(vec![]),
            _ => None,
        })
    }
}

fn langue_par_defaut() -> String {
    "fr".into()
}

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct Scene {
    /// Chemin relatif à la racine du projet, séparateur `/`.
    pub chemin: String,
    pub titre: String,
    pub statut: Option<String>,
    /// Étiquettes libres de la scène (clé `etiquettes` de l'en-tête).
    pub etiquettes: Vec<String>,
    pub mots: usize,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct Chapitre {
    pub chemin: String,
    pub titre: String,
    /// Chemin du regroupement (livre, partie…) qui contient directement ce chapitre
    /// (aucun : chapitre à la racine du manuscrit).
    pub livre: Option<String>,
    pub scenes: Vec<Scene>,
    /// Page hors récit (avertissement, remerciements…) : ni numérotée, ni comptée, ni analysée.
    /// En-tête `hors_recit: true` de `_chapitre.md`.
    pub hors_recit: bool,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct Livre {
    pub chemin: String,
    pub titre: String,
    /// Regroupement qui contient celui-ci (aucun : racine du manuscrit).
    pub parent: Option<String>,
    /// Profondeur : 0 à la racine, 1 dans un regroupement, etc.
    pub niveau: u32,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct Fiche {
    pub chemin: String,
    pub nom: String,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct TypeFiche {
    /// Identifiant du type, par exemple `personnages`.
    pub id: String,
    /// D'où vient le modèle : `application` (commun à tous les romans) ou `roman`
    /// (fichier `modeles/<id>.schema.json` du roman, qui remplace celui de l'application).
    pub source: String,
    /// Le modèle (schéma JSON) qui décrit les champs.
    pub modele: Value,
    pub fiches: Vec<Fiche>,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct Projet {
    pub racine: String,
    pub infos: InfosProjet,
    /// Regroupements de chapitres (livres, parties, tomes…), dans l'ordre de lecture
    /// (un regroupement avant ce qu'il contient).
    pub livres: Vec<Livre>,
    /// Tous les chapitres dans l'ordre de lecture, livres compris.
    pub chapitres: Vec<Chapitre>,
    pub types_fiches: Vec<TypeFiche>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Default)]
pub struct Document {
    /// Champs de l'en-tête YAML.
    pub meta: Map<String, Value>,
    /// Texte Markdown.
    pub corps: String,
}

// ---------------------------------------------------------------- chemins

/// Résout un chemin relatif en refusant tout ce qui sort du projet.
pub fn resoudre(racine: &Path, relatif: &str) -> Resultat<PathBuf> {
    let rel = Path::new(relatif);
    if relatif.is_empty() || rel.is_absolute() {
        return Err(Erreur::CheminInterdit(relatif.into()));
    }
    for c in rel.components() {
        if !matches!(c, Component::Normal(_)) {
            return Err(Erreur::CheminInterdit(relatif.into()));
        }
    }
    Ok(racine.join(rel))
}

pub(crate) fn relatif(racine: &Path, chemin: &Path) -> String {
    chemin
        .strip_prefix(racine)
        .unwrap_or(chemin)
        .components()
        .map(|c| c.as_os_str().to_string_lossy().into_owned())
        .collect::<Vec<_>>()
        .join("/")
}

/// Transforme un titre en nom de fichier sûr : « L'arrivée au port » → `larrivee-au-port`.
pub fn slug(titre: &str) -> String {
    let mut s = String::new();
    for c in titre.chars().flat_map(sans_accent) {
        if c.is_ascii_alphanumeric() {
            s.push(c.to_ascii_lowercase());
        } else if (c.is_whitespace() || c == '-' || c == '_') && !s.ends_with('-') && !s.is_empty() {
            s.push('-');
        }
    }
    let s = s.trim_end_matches('-').to_string();
    if s.is_empty() { "sans-titre".into() } else { s }
}

fn sans_accent(c: char) -> Vec<char> {
    let r = match c {
        'à' | 'â' | 'ä' | 'á' | 'ã' => "a",
        'À' | 'Â' | 'Ä' | 'Á' | 'Ã' => "A",
        'é' | 'è' | 'ê' | 'ë' => "e",
        'É' | 'È' | 'Ê' | 'Ë' => "E",
        'î' | 'ï' | 'í' => "i",
        'Î' | 'Ï' | 'Í' => "I",
        'ô' | 'ö' | 'ó' | 'õ' => "o",
        'Ô' | 'Ö' | 'Ó' | 'Õ' => "O",
        'ù' | 'û' | 'ü' | 'ú' => "u",
        'Ù' | 'Û' | 'Ü' | 'Ú' => "U",
        'ç' => "c",
        'Ç' => "C",
        'ñ' => "n",
        'œ' => "oe",
        'Œ' => "OE",
        'æ' => "ae",
        'Æ' => "AE",
        _ => return vec![c],
    };
    r.chars().collect()
}

/// Écriture atomique : on écrit un fichier temporaire puis on le renomme,
/// pour ne jamais laisser un fichier à moitié écrit (coupure, synchro cloud).
pub(crate) fn ecrire_atomique(chemin: &Path, contenu: &[u8]) -> Resultat<()> {
    if let Some(parent) = chemin.parent() {
        fs::create_dir_all(parent)?;
    }
    let nom = chemin.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
    let tmp = chemin.with_file_name(format!(".{nom}.tmp"));
    fs::write(&tmp, contenu)?;
    fs::rename(&tmp, chemin)?;
    Ok(())
}

/// Premier nom libre de la forme `NNN-slug` dans un dossier.
pub(crate) fn prochain_nom(dossier: &Path, titre: &str, extension: &str, largeur: usize) -> Resultat<PathBuf> {
    let mut max = 0u32;
    if dossier.exists() {
        for e in fs::read_dir(dossier)? {
            let nom = e?.file_name().to_string_lossy().into_owned();
            if let Some(n) = nom.split('-').next().and_then(|p| p.parse::<u32>().ok()) {
                max = max.max(n);
            }
        }
    }
    let nom = format!("{:0largeur$}-{}{}", max + 1, slug(titre), extension, largeur = largeur);
    Ok(dossier.join(nom))
}

// ---------------------------------------------------------------- documents

/// Sépare l'en-tête YAML (entre deux lignes `---`) du corps Markdown.
pub fn analyser_document(texte: &str, fichier: &str) -> Resultat<Document> {
    let texte = texte.strip_prefix('\u{feff}').unwrap_or(texte);
    let normalise = texte.replace("\r\n", "\n");
    if let Some(reste) = normalise.strip_prefix("---\n") {
        let (yaml, corps) = match reste.find("\n---\n") {
            Some(i) => (&reste[..i], &reste[i + 5..]),
            None => match reste.strip_suffix("\n---") {
                Some(y) => (y, ""),
                None => return Ok(Document { meta: Map::new(), corps: normalise }),
            },
        };
        let meta: Map<String, Value> = if yaml.trim().is_empty() {
            Map::new()
        } else {
            serde_norway::from_str(yaml).map_err(|e| Erreur::Yaml {
                fichier: fichier.into(),
                message: e.to_string(),
            })?
        };
        let corps = corps.strip_prefix('\n').unwrap_or(corps);
        return Ok(Document { meta, corps: corps.to_string() });
    }
    Ok(Document { meta: Map::new(), corps: normalise })
}

pub fn formater_document(doc: &Document) -> Resultat<String> {
    let mut sortie = String::new();
    if !doc.meta.is_empty() {
        let yaml = serde_norway::to_string(&doc.meta).map_err(|e| Erreur::Yaml {
            fichier: String::new(),
            message: e.to_string(),
        })?;
        sortie.push_str("---\n");
        sortie.push_str(&yaml);
        if !yaml.ends_with('\n') {
            sortie.push('\n');
        }
        sortie.push_str("---\n\n");
    }
    sortie.push_str(&doc.corps);
    if !sortie.ends_with('\n') {
        sortie.push('\n');
    }
    Ok(sortie)
}

pub fn lire_document(racine: &Path, chemin: &str) -> Resultat<Document> {
    let complet = resoudre(racine, chemin)?;
    let texte = fs::read_to_string(&complet)?;
    analyser_document(&texte, chemin)
}

pub fn ecrire_document(racine: &Path, chemin: &str, doc: &Document) -> Resultat<()> {
    let complet = resoudre(racine, chemin)?;
    ecrire_atomique(&complet, formater_document(doc)?.as_bytes())
}

/// Nombre de mots du texte, sans compter la syntaxe Markdown courante.
pub fn compter_mots(corps: &str) -> usize {
    corps
        .lines()
        // Une image liée à une fiche n'est pas du texte du roman.
        .filter(|l| !(l.trim_start().starts_with("![") && l.contains("){fiche=")))
        .map(|l| {
            sans_notes(texte_de_ligne(l))
                .split_whitespace()
                .filter(|m| m.chars().any(|c| c.is_alphanumeric()))
                .count()
        })
        .sum()
}

/// Retire les notes `^[…]` (crochets imbriqués et caractères échappés compris) :
/// elles ne comptent pas dans le texte du roman.
fn sans_notes(ligne: &str) -> std::borrow::Cow<'_, str> {
    if !ligne.contains("^[") {
        return ligne.into();
    }
    let mut sortie = String::with_capacity(ligne.len());
    let mut c = ligne.chars().peekable();
    while let Some(x) = c.next() {
        if x == '\\' {
            sortie.push(x);
            if let Some(y) = c.next() {
                sortie.push(y);
            }
        } else if x == '^' && c.peek() == Some(&'[') {
            c.next();
            let mut profondeur = 1;
            while let Some(y) = c.next() {
                match y {
                    '\\' => {
                        c.next();
                    }
                    '[' => profondeur += 1,
                    ']' => {
                        profondeur -= 1;
                        if profondeur == 0 {
                            break;
                        }
                    }
                    _ => {}
                }
            }
            sortie.push(' ');
        } else {
            sortie.push(x);
        }
    }
    sortie.into()
}

/// Retire d'une ligne les marques qui ne sont pas du texte :
/// puce ou numéro de liste au début, alignement `{align=…}` à la fin.
fn texte_de_ligne(ligne: &str) -> &str {
    let mut l = ligne.trim();
    if let Some(debut) = l.rfind(" {align=") {
        if l.ends_with('}') {
            l = &l[..debut];
        }
    }
    if let Some(reste) = l.strip_prefix("- ") {
        return reste;
    }
    let chiffres = l.chars().take_while(|c| c.is_ascii_digit()).count();
    if chiffres > 0 {
        if let Some(reste) = l[chiffres..].strip_prefix(". ") {
            return reste;
        }
    }
    l
}

/// Une copie de conflit (« scene (conflit 2026-12-15 16h27).md ») porte le même titre que
/// l'original : on ajoute la mention au titre affiché pour les distinguer.
pub(crate) fn avec_marque_conflit(titre: String, nom_fichier: &str) -> String {
    match nom_fichier.find(" (conflit ") {
        Some(i) => {
            let marque = nom_fichier[i + 1..].trim_end_matches(".md");
            if titre.contains(marque) { titre } else { format!("{titre} {marque}") }
        }
        None => titre,
    }
}

fn titre_depuis_nom(nom: &str) -> String {
    let sans_ext = nom.trim_end_matches(".md");
    let sans_num = match sans_ext.split_once('-') {
        Some((n, reste)) if n.chars().all(|c| c.is_ascii_digit()) => reste,
        _ => sans_ext,
    };
    let mut t = sans_num.replace('-', " ");
    if let Some(premiere) = t.get(..1) {
        t = premiere.to_uppercase() + &t[1..];
    }
    t
}

pub(crate) fn texte_meta(meta: &Map<String, Value>, cle: &str) -> Option<String> {
    meta.get(cle).and_then(|v| v.as_str()).map(str::to_string).filter(|s| !s.is_empty())
}

// ---------------------------------------------------------------- projet

pub fn creer_projet(racine: &Path, titre: &str) -> Resultat<Projet> {
    if racine.exists() && fs::read_dir(racine)?.next().is_some() {
        return Err(Erreur::DossierNonVide);
    }
    fs::create_dir_all(racine)?;
    let infos = InfosProjet { titre: titre.into(), langue: "fr".into(), format: VERSION_FORMAT, decoupage: None, niveaux: None };
    ecrire_atomique(&racine.join(FICHIER_PROJET), serde_json::to_string_pretty(&infos)?.as_bytes())?;
    for d in [DOSSIER_MANUSCRIT, DOSSIER_FICHES, DOSSIER_MODELES, DOSSIER_MEDIAS] {
        fs::create_dir_all(racine.join(d))?;
    }
    ecrire_atomique(&racine.join(".gitignore"), b".cache/\n")?;
    // Les modèles de fiches viennent de l'application ; le dossier `modeles/`
    // du roman ne contient que ceux qu'on remplace pour ce roman.
    let chapitre = creer_chapitre(racine, "Premier chapitre")?;
    creer_scene(racine, &chapitre, "Première scène")?;
    ouvrir_projet(racine)
}

/// Place les modèles de base (personnages, lieux) dans le dossier des modèles
/// de l'application s'il n'en contient encore aucun.
pub fn initialiser_modeles(dossier: &Path) -> Resultat<()> {
    fs::create_dir_all(dossier)?;
    let deja = fs::read_dir(dossier)?
        .filter_map(|e| e.ok())
        .any(|e| e.file_name().to_string_lossy().ends_with(".schema.json"));
    if !deja {
        ecrire_atomique(&dossier.join("personnages.schema.json"), serde_json::to_string_pretty(&modele_personnage())?.as_bytes())?;
        ecrire_atomique(&dossier.join("lieux.schema.json"), serde_json::to_string_pretty(&modele_lieu())?.as_bytes())?;
    }
    Ok(())
}

pub fn modele_personnage() -> Value {
    serde_json::json!({
        "title": "Personnages",
        "titleSingular": "Personnage",
        "type": "object",
        "properties": {
            "nom": { "type": "string", "title": "Nom" },
            "portrait": { "type": "string", "format": "image", "title": "Portrait" },
            "role": { "type": "string", "title": "Rôle", "enum": ["Protagoniste", "Antagoniste", "Secondaire", "Figurant"] },
            "age": { "type": "number", "title": "Âge" },
            "naissance": { "type": "string", "format": "date-souple", "title": "Naissance", "description": "Une date (12 mars 1908) ou un texte (vers 1908, printemps 1912) ; apparaît dans la chronologie" },
            "apparence": { "type": "string", "format": "textarea", "title": "Apparence" },
            "lieu": { "type": "string", "format": "fiche", "x-type-fiche": "lieux", "title": "Lieu principal" }
        },
        "x-ordre": ["nom", "portrait", "role", "age", "naissance", "apparence", "lieu"]
    })
}

pub fn modele_lieu() -> Value {
    serde_json::json!({
        "title": "Lieux",
        "titleSingular": "Lieu",
        "type": "object",
        "properties": {
            "nom": { "type": "string", "title": "Nom" },
            "image": { "type": "string", "format": "image", "title": "Image" },
            "description": { "type": "string", "format": "textarea", "title": "Description" }
        },
        "x-ordre": ["nom", "image", "description"]
    })
}

pub fn ouvrir_projet(racine: &Path) -> Resultat<Projet> {
    ouvrir_projet_avec_modeles(racine, None)
}

/// Ouvre un roman en combinant les modèles de fiches de l'application
/// (`modeles_appli`) et ceux du roman, qui ont la priorité à identifiant égal.
pub fn ouvrir_projet_avec_modeles(racine: &Path, modeles_appli: Option<&Path>) -> Resultat<Projet> {
    let fichier = racine.join(FICHIER_PROJET);
    if !fichier.exists() {
        return Err(Erreur::PasUnProjet);
    }
    let infos: InfosProjet = serde_json::from_str(&fs::read_to_string(fichier)?)?;
    let (livres, chapitres) = lister_manuscrit(racine)?;
    Ok(Projet {
        racine: racine.to_string_lossy().into_owned(),
        infos,
        livres,
        chapitres,
        types_fiches: lister_types_fiches(racine, modeles_appli)?,
    })
}

pub(crate) fn entrees_triees(dossier: &Path) -> Resultat<Vec<PathBuf>> {
    if !dossier.exists() {
        return Ok(vec![]);
    }
    let mut v: Vec<PathBuf> = fs::read_dir(dossier)?
        .filter_map(|e| e.ok().map(|e| e.path()))
        .filter(|p| {
            let nom = p.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
            !nom.starts_with('.')
        })
        .collect();
    v.sort();
    Ok(v)
}

fn titre_de_dossier(racine: &Path, dossier: &Path, fichier_meta: &str) -> Resultat<String> {
    let nom = dossier.file_name().unwrap().to_string_lossy().into_owned();
    let mut titre = titre_depuis_nom(&nom);
    let f = dossier.join(fichier_meta);
    if f.exists() {
        let doc = lire_document(racine, &relatif(racine, &f))?;
        if let Some(t) = texte_meta(&doc.meta, "titre") {
            titre = t;
        }
    }
    Ok(titre)
}

fn lire_chapitre(racine: &Path, dossier: &Path, livre: Option<String>) -> Resultat<Chapitre> {
    let chemin = relatif(racine, dossier);
    let titre = titre_de_dossier(racine, dossier, FICHIER_CHAPITRE)?;
    let meta_chapitre = dossier.join(FICHIER_CHAPITRE);
    let hors_recit = meta_chapitre.exists()
        && lire_document(racine, &relatif(racine, &meta_chapitre))?
            .meta
            .get("hors_recit")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
    let mut scenes = vec![];
    for f in entrees_triees(dossier)? {
        let nom_f = f.file_name().unwrap().to_string_lossy().into_owned();
        if !f.is_file() || !nom_f.ends_with(".md") || nom_f.starts_with('_') {
            continue;
        }
        let chemin_s = relatif(racine, &f);
        let doc = lire_document(racine, &chemin_s)?;
        scenes.push(Scene {
            titre: avec_marque_conflit(texte_meta(&doc.meta, "titre").unwrap_or_else(|| titre_depuis_nom(&nom_f)), &nom_f),
            statut: texte_meta(&doc.meta, "statut"),
            etiquettes: doc
                .meta
                .get("etiquettes")
                .and_then(|v| v.as_array())
                .map(|a| a.iter().filter_map(|e| e.as_str()).map(str::to_string).collect())
                .unwrap_or_default(),
            mots: compter_mots(&doc.corps),
            chemin: chemin_s,
        });
    }
    Ok(Chapitre { chemin, titre, livre, scenes, hors_recit })
}

/// Livres et chapitres (dans l'ordre de lecture) du manuscrit.
fn lister_manuscrit(racine: &Path) -> Resultat<(Vec<Livre>, Vec<Chapitre>)> {
    fn parcourir(
        racine: &Path,
        dossier: &Path,
        parent: Option<String>,
        niveau: u32,
        livres: &mut Vec<Livre>,
        chapitres: &mut Vec<Chapitre>,
    ) -> Resultat<()> {
        for d in entrees_triees(dossier)? {
            if !d.is_dir() {
                continue;
            }
            if structure::est_livre(&d) {
                let chemin = relatif(racine, &d);
                livres.push(Livre {
                    chemin: chemin.clone(),
                    titre: titre_de_dossier(racine, &d, structure::FICHIER_LIVRE)?,
                    parent: parent.clone(),
                    niveau,
                });
                parcourir(racine, &d, Some(chemin), niveau + 1, livres, chapitres)?;
            } else {
                chapitres.push(lire_chapitre(racine, &d, parent.clone())?);
            }
        }
        Ok(())
    }
    let mut livres = vec![];
    let mut chapitres = vec![];
    parcourir(racine, &racine.join(DOSSIER_MANUSCRIT), None, 0, &mut livres, &mut chapitres)?;
    Ok((livres, chapitres))
}

fn lire_modeles(dossier: &Path, source: &str, sortie: &mut std::collections::BTreeMap<String, (String, Value)>) -> Resultat<()> {
    for f in entrees_triees(dossier)? {
        let nom = f.file_name().unwrap().to_string_lossy().into_owned();
        let Some(id) = nom.strip_suffix(".schema.json") else { continue };
        // `_scene` (champs des scènes) et autres modèles réservés : pas des types de fiches.
        if id.starts_with('_') {
            continue;
        }
        let modele: Value = serde_json::from_str(&fs::read_to_string(&f)?)
            .map_err(|e| Erreur::Autre(format!("modèle {nom} : {e}")))?;
        sortie.insert(id.to_string(), (source.to_string(), modele));
    }
    Ok(())
}

fn lister_types_fiches(racine: &Path, modeles_appli: Option<&Path>) -> Resultat<Vec<TypeFiche>> {
    let mut modeles = std::collections::BTreeMap::new();
    if let Some(d) = modeles_appli {
        lire_modeles(d, "application", &mut modeles)?;
    }
    lire_modeles(&racine.join(DOSSIER_MODELES), "roman", &mut modeles)?;
    let mut types = vec![];
    for (id, (source, modele)) in modeles {
        let id = id.as_str();
        let mut fiches = vec![];
        for fiche in entrees_triees(&racine.join(DOSSIER_FICHES).join(id))? {
            let nom_f = fiche.file_name().unwrap().to_string_lossy().into_owned();
            if !nom_f.ends_with(".md") {
                continue;
            }
            let chemin = relatif(racine, &fiche);
            let doc = lire_document(racine, &chemin)?;
            fiches.push(Fiche {
                nom: avec_marque_conflit(texte_meta(&doc.meta, "nom").unwrap_or_else(|| titre_depuis_nom(&nom_f)), &nom_f),
                chemin,
            });
        }
        types.push(TypeFiche { id: id.to_string(), source, modele, fiches });
    }
    Ok(types)
}

pub fn creer_chapitre(racine: &Path, titre: &str) -> Resultat<String> {
    let dossier = prochain_nom(&racine.join(DOSSIER_MANUSCRIT), titre, "", 2)?;
    fs::create_dir_all(&dossier)?;
    let mut meta = Map::new();
    meta.insert("titre".into(), Value::String(titre.into()));
    let chemin = relatif(racine, &dossier);
    ecrire_document(racine, &format!("{chemin}/{FICHIER_CHAPITRE}"), &Document { meta, corps: String::new() })?;
    Ok(chemin)
}

pub fn creer_scene(racine: &Path, chapitre: &str, titre: &str) -> Resultat<String> {
    let dossier = resoudre(racine, chapitre)?;
    let fichier = prochain_nom(&dossier, titre, ".md", 3)?;
    let mut meta = Map::new();
    meta.insert("titre".into(), Value::String(titre.into()));
    meta.insert("statut".into(), Value::String("À écrire".into()));
    let chemin = relatif(racine, &fichier);
    ecrire_document(racine, &chemin, &Document { meta, corps: String::new() })?;
    Ok(chemin)
}

pub fn creer_fiche(racine: &Path, type_fiche: &str, nom: &str) -> Resultat<String> {
    let dossier = resoudre(racine, &format!("{DOSSIER_FICHES}/{type_fiche}"))?;
    fs::create_dir_all(&dossier)?;
    let base = slug(nom);
    let mut fichier = dossier.join(format!("{base}.md"));
    let mut n = 2;
    while fichier.exists() {
        fichier = dossier.join(format!("{base}-{n}.md"));
        n += 1;
    }
    let mut meta = Map::new();
    meta.insert("nom".into(), Value::String(nom.into()));
    let chemin = relatif(racine, &fichier);
    ecrire_document(racine, &chemin, &Document { meta, corps: String::new() })?;
    Ok(chemin)
}

/// Copie une image dans `medias/` et renvoie son chemin relatif.
/// Copie une image dans `medias/` et renvoie son chemin relatif. Si la même image
/// (même contenu) y est déjà, elle est réutilisée au lieu d'être copiée à nouveau.
pub fn importer_media(racine: &Path, source: &Path) -> Resultat<String> {
    let dossier = racine.join(DOSSIER_MEDIAS);
    fs::create_dir_all(&dossier)?;
    let donnees = fs::read(source)?;
    let mut presents: Vec<PathBuf> = fs::read_dir(&dossier)?
        .filter_map(|e| e.ok().map(|e| e.path()))
        .filter(|p| p.is_file())
        .collect();
    presents.sort();
    for p in presents {
        if fs::metadata(&p).map(|m| m.len()).ok() == Some(donnees.len() as u64) && fs::read(&p)? == donnees {
            return Ok(relatif(racine, &p));
        }
    }
    let ext = source.extension().map(|e| e.to_string_lossy().to_lowercase()).unwrap_or_default();
    let base = slug(&source.file_stem().map(|s| s.to_string_lossy().into_owned()).unwrap_or_default());
    let mut cible = dossier.join(format!("{base}.{ext}"));
    let mut n = 2;
    while cible.exists() {
        cible = dossier.join(format!("{base}-{n}.{ext}"));
        n += 1;
    }
    ecrire_atomique(&cible, &donnees)?;
    Ok(relatif(racine, &cible))
}

/// Images de `medias/` qu'aucun fichier du projet (scènes, fiches, chronologie, idées,
/// réglages…) ne mentionne. Chemins relatifs, triés.
pub fn medias_inutilises(racine: &Path) -> Resultat<Vec<String>> {
    let dossier = racine.join(DOSSIER_MEDIAS);
    if !dossier.is_dir() {
        return Ok(vec![]);
    }
    fn textes(d: &Path, sortie: &mut String) -> Resultat<()> {
        for e in fs::read_dir(d)? {
            let p = e?.path();
            let nom = p.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
            if p.is_dir() {
                if !nom.starts_with('.') && nom != DOSSIER_MEDIAS {
                    textes(&p, sortie)?;
                }
            } else if matches!(p.extension().and_then(|e| e.to_str()), Some("md" | "json" | "yaml" | "yml" | "txt")) {
                sortie.push_str(&fs::read_to_string(&p).unwrap_or_default());
                sortie.push('\n');
            }
        }
        Ok(())
    }
    let mut tout = String::new();
    textes(racine, &mut tout)?;
    let mut inutiles = vec![];
    for e in fs::read_dir(&dossier)? {
        let p = e?.path();
        if !p.is_file() {
            continue;
        }
        let rel = relatif(racine, &p);
        if !tout.contains(&rel) {
            inutiles.push(rel);
        }
    }
    inutiles.sort();
    Ok(inutiles)
}

pub fn type_mime(chemin: &str) -> &'static str {
    match chemin.rsplit('.').next().map(|e| e.to_ascii_lowercase()).as_deref() {
        Some("png") => "image/png",
        Some("jpg") | Some("jpeg") => "image/jpeg",
        Some("gif") => "image/gif",
        Some("webp") => "image/webp",
        Some("svg") => "image/svg+xml",
        _ => "application/octet-stream",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn slug_retire_accents_et_ponctuation() {
        assert_eq!(slug("L'arrivée au port !"), "larrivee-au-port");
        assert_eq!(slug("  Œuvre   d'été "), "oeuvre-dete");
        assert_eq!(slug("???"), "sans-titre");
        assert_eq!(avec_marque_conflit("Le quai".into(), "001-le-quai (conflit 2026-12-15 16h27).md"), "Le quai (conflit 2026-12-15 16h27)");
        assert_eq!(avec_marque_conflit("Le quai".into(), "001-le-quai.md"), "Le quai");
    }

    #[test]
    fn resoudre_refuse_les_sorties_du_projet() {
        let r = Path::new("/projet");
        assert!(resoudre(r, "../secret").is_err());
        assert!(resoudre(r, "/etc/passwd").is_err());
        assert!(resoudre(r, "manuscrit/../../x").is_err());
        assert!(resoudre(r, "").is_err());
        assert_eq!(resoudre(r, "manuscrit/a.md").unwrap(), r.join("manuscrit/a.md"));
    }

    #[test]
    fn document_aller_retour() {
        let texte = "---\ntitre: Le départ\nstatut: Brouillon\n---\n\nAlice arrive au port.\n";
        let doc = analyser_document(texte, "x.md").unwrap();
        assert_eq!(doc.meta["titre"], "Le départ");
        assert_eq!(doc.corps, "Alice arrive au port.\n");
        let refait = analyser_document(&formater_document(&doc).unwrap(), "x.md").unwrap();
        assert_eq!(refait, doc);
    }

    #[test]
    fn document_sans_entete() {
        let doc = analyser_document("Juste du texte.\r\n", "x.md").unwrap();
        assert!(doc.meta.is_empty());
        assert_eq!(doc.corps, "Juste du texte.\n");
    }

    #[test]
    fn entete_yaml_invalide_est_signale() {
        assert!(analyser_document("---\ntitre: [ouvert\n---\ntexte", "x.md").is_err());
    }

    #[test]
    fn compte_les_mots() {
        // Comme les traitements de texte : « l'arrivée » compte pour un mot.
        assert_eq!(compter_mots("L'arrivée d'Alice — enfin !"), 3);
        assert_eq!(compter_mots(""), 0);
        assert_eq!(compter_mots("- un\n1. deux trois\nquatre {align=center}\n~~cinq~~ <u>six</u> ==sept=="), 7);
        assert_eq!(compter_mots("Un deux.\n\n![Alice sur le quai](medias/a.png){fiche=fiches/personnages/a.md}\n"), 2);
        assert_eq!(compter_mots("Le phare.^[Note [imbriquée] \\] longue] Fin \\^[pas une note]"), 6);
    }

    #[test]
    fn cycle_de_vie_d_un_projet() {
        let tmp = tempfile::tempdir().unwrap();
        let racine = tmp.path().join("MonRoman");
        let modeles = tmp.path().join("_modeles");
        initialiser_modeles(&modeles).unwrap();
        let p = creer_projet(&racine, "Mon roman").unwrap();
        assert!(p.types_fiches.is_empty(), "un nouveau roman n'a pas de modèle propre");
        let p = ouvrir_projet_avec_modeles(&racine, Some(&modeles)).unwrap();
        assert_eq!(p.infos.titre, "Mon roman");
        assert_eq!(p.chapitres.len(), 1);
        assert_eq!(p.chapitres[0].titre, "Premier chapitre");
        assert_eq!(p.chapitres[0].scenes[0].titre, "Première scène");
        assert_eq!(p.types_fiches.iter().map(|t| t.id.as_str()).collect::<Vec<_>>(), ["lieux", "personnages"]);

        // Refus de créer un projet dans un dossier non vide.
        assert!(matches!(creer_projet(&racine, "x"), Err(Erreur::DossierNonVide)));

        let scene = p.chapitres[0].scenes[0].chemin.clone();
        assert_eq!(scene, "manuscrit/01-premier-chapitre/001-premiere-scene.md");
        let mut doc = lire_document(&racine, &scene).unwrap();
        doc.corps = "Alice arrive au port.\n\n![Alice](medias/alice.jpg){fiche=fiches/personnages/alice.md}\n".into();
        ecrire_document(&racine, &scene, &doc).unwrap();

        let s2 = creer_scene(&racine, &p.chapitres[0].chemin, "La tempête").unwrap();
        assert!(s2.ends_with("002-la-tempete.md"));
        let c2 = creer_chapitre(&racine, "Deuxième chapitre").unwrap();
        assert_eq!(c2, "manuscrit/02-deuxieme-chapitre");

        let f = creer_fiche(&racine, "personnages", "Alice").unwrap();
        assert_eq!(f, "fiches/personnages/alice.md");
        let f2 = creer_fiche(&racine, "personnages", "Alice").unwrap();
        assert_eq!(f2, "fiches/personnages/alice-2.md");

        let p = ouvrir_projet_avec_modeles(&racine, Some(&modeles)).unwrap();
        assert_eq!(p.chapitres.len(), 2);
        assert_eq!(p.chapitres[0].scenes.len(), 2);
        assert_eq!(p.chapitres[0].scenes[0].mots, 4);
        let perso = p.types_fiches.iter().find(|t| t.id == "personnages").unwrap();
        assert_eq!(perso.fiches.len(), 2);
        assert_eq!(perso.fiches[0].nom, "Alice");
        assert_eq!(perso.source, "application");

        // Un modèle du roman remplace celui de l'application.
        fs::write(racine.join("modeles/personnages.schema.json"), r#"{"title":"Héros","properties":{}}"#).unwrap();
        let p = ouvrir_projet_avec_modeles(&racine, Some(&modeles)).unwrap();
        let perso = p.types_fiches.iter().find(|t| t.id == "personnages").unwrap();
        assert_eq!((perso.source.as_str(), perso.modele["title"].as_str()), ("roman", Some("Héros")));
        assert_eq!(perso.fiches.len(), 2);
        assert_eq!(p.types_fiches.len(), 2);

        // Aucun fichier temporaire ne reste après les écritures atomiques.
        let restes: Vec<_> = walk(&racine).into_iter().filter(|p| p.to_string_lossy().ends_with(".tmp")).collect();
        assert!(restes.is_empty(), "{restes:?}");
    }

    #[test]
    fn importer_une_image() {
        let tmp = tempfile::tempdir().unwrap();
        let racine = tmp.path().join("R");
        creer_projet(&racine, "R").unwrap();
        let src = tmp.path().join("Portrait d'Alice.JPG");
        fs::write(&src, b"img").unwrap();
        assert_eq!(importer_media(&racine, &src).unwrap(), "medias/portrait-dalice.jpg");
        // La même image n'est pas copiée deux fois, même sous un autre nom.
        assert_eq!(importer_media(&racine, &src).unwrap(), "medias/portrait-dalice.jpg");
        let copie = tmp.path().join("autre nom.jpg");
        fs::write(&copie, b"img").unwrap();
        assert_eq!(importer_media(&racine, &copie).unwrap(), "medias/portrait-dalice.jpg");
        // Une autre image du même nom en reçoit un nouveau.
        fs::write(&src, b"img2").unwrap();
        assert_eq!(importer_media(&racine, &src).unwrap(), "medias/portrait-dalice-2.jpg");
        assert_eq!(type_mime("medias/portrait-dalice.jpg"), "image/jpeg");
    }

    #[test]
    fn images_inutilisees() {
        let tmp = tempfile::tempdir().unwrap();
        let racine = tmp.path().join("R");
        creer_projet(&racine, "R").unwrap();
        fs::create_dir_all(racine.join("medias")).unwrap();
        for n in ["a.png", "b.png", "c.png"] {
            fs::write(racine.join("medias").join(n), n).unwrap();
        }
        fs::create_dir_all(racine.join("fiches/personnages")).unwrap();
        fs::write(racine.join("fiches/personnages/x.md"), "---\nportrait: medias/a.png\n---\n").unwrap();
        fs::create_dir_all(racine.join("manuscrit/01")).unwrap();
        fs::write(racine.join("manuscrit/01/001.md"), "![x](medias/b.png){fiche=fiches/personnages/x.md}\n").unwrap();
        assert_eq!(medias_inutilises(&racine).unwrap(), ["medias/c.png"]);
    }

    fn walk(d: &Path) -> Vec<PathBuf> {
        let mut v = vec![];
        for e in fs::read_dir(d).unwrap() {
            let p = e.unwrap().path();
            if p.is_dir() { v.extend(walk(&p)); } else { v.push(p); }
        }
        v
    }
}
