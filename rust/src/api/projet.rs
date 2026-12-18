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
    pub etiquettes: Vec<String>,
    pub mots: u32,
}

pub struct ChapitreInfo {
    pub chemin: String,
    pub titre: String,
    /// Chemin du livre qui contient le chapitre (aucun : chapitre hors livre).
    pub livre: Option<String>,
    pub scenes: Vec<SceneInfo>,
    /// Page hors récit : ni numérotée, ni comptée, ni analysée.
    pub hors_recit: bool,
}

/// Regroupement de chapitres (livre, partie, tome…).
pub struct LivreInfo {
    pub chemin: String,
    pub titre: String,
    /// Regroupement qui le contient (aucun : racine du manuscrit).
    pub parent: Option<String>,
    /// Profondeur : 0 à la racine.
    pub niveau: u32,
}

pub struct FicheInfo {
    pub chemin: String,
    pub nom: String,
}

pub struct TypeFicheInfo {
    pub id: String,
    /// `application` ou `roman` (modèle propre au roman).
    pub source: String,
    /// Modèle de la fiche (schéma JSON), sérialisé.
    pub modele_json: String,
    pub fiches: Vec<FicheInfo>,
}

pub struct ProjetInfo {
    pub racine: String,
    pub titre: String,
    /// Structure propre au roman : noms des niveaux au-dessus du chapitre
    /// (vide : Chapitre > Scène) ; aucune : celle de l'application.
    pub niveaux: Option<Vec<String>>,
    pub livres: Vec<LivreInfo>,
    /// Tous les chapitres, dans l'ordre de lecture (livres compris).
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
    let niveaux = p.infos.niveaux_du_roman();
    ProjetInfo {
        racine: p.racine,
        titre: p.infos.titre,
        niveaux,
        livres: p
            .livres
            .into_iter()
            .map(|l| LivreInfo { chemin: l.chemin, titre: l.titre, parent: l.parent, niveau: l.niveau })
            .collect(),
        chapitres: p
            .chapitres
            .into_iter()
            .map(|c| ChapitreInfo {
                chemin: c.chemin,
                titre: c.titre,
                livre: c.livre,
                scenes: c
                    .scenes
                    .into_iter()
                    .map(|s| SceneInfo { chemin: s.chemin, titre: s.titre, statut: s.statut, etiquettes: s.etiquettes, mots: s.mots as u32 })
                    .collect(),
                hors_recit: c.hors_recit,
            })
            .collect(),
        types_fiches: p
            .types_fiches
            .into_iter()
            .map(|t| TypeFicheInfo {
                id: t.id,
                source: t.source,
                modele_json: t.modele.to_string(),
                fiches: t.fiches.into_iter().map(|f| FicheInfo { chemin: f.chemin, nom: f.nom }).collect(),
            })
            .collect(),
    }
}

/// Crée un roman. `modeles_appli` : dossier des modèles de fiches de l'application.
pub fn creer_projet(dossier: String, titre: String, modeles_appli: Option<String>) -> Result<ProjetInfo, String> {
    noyau::creer_projet(Path::new(&dossier), &titre).map_err(texte_erreur)?;
    ouvrir_projet(dossier, modeles_appli)
}

/// Ouvre un roman ; ses modèles de fiches remplacent ceux de l'application à identifiant égal.
pub fn ouvrir_projet(dossier: String, modeles_appli: Option<String>) -> Result<ProjetInfo, String> {
    noyau::ouvrir_projet_avec_modeles(Path::new(&dossier), modeles_appli.as_deref().map(Path::new))
        .map(convertir)
        .map_err(texte_erreur)
}

/// Crée les modèles de base dans le dossier des modèles de l'application s'il est vide.
pub fn initialiser_modeles(dossier: String) -> Result<(), String> {
    noyau::initialiser_modeles(Path::new(&dossier)).map_err(texte_erreur)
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

/// Crée un livre à la fin du manuscrit ; renvoie son chemin.
pub fn creer_livre(racine: String, titre: String) -> Result<String, String> {
    noyau::structure::creer_livre(Path::new(&racine), &titre).map_err(texte_erreur)
}

/// Crée un regroupement à la fin d'un autre (`parent`) ou du manuscrit (`parent` vide).
pub fn creer_livre_dans(racine: String, parent: String, titre: String) -> Result<String, String> {
    noyau::structure::creer_livre_dans(Path::new(&racine), &parent, &titre).map_err(texte_erreur)
}

/// Crée un chapitre à la fin d'un livre (`parent`) ou du manuscrit (`parent` vide).
pub fn creer_chapitre_dans(racine: String, parent: String, titre: String) -> Result<String, String> {
    noyau::structure::creer_chapitre_dans(Path::new(&racine), &parent, &titre).map_err(texte_erreur)
}

/// Déplace une scène, un chapitre ou un livre dans `parent` (chapitre, livre, ou vide pour la
/// racine du manuscrit), à la position donnée.
pub fn deplacer_element(racine: String, element: String, parent: String, position: u32) -> Result<Deplacement, String> {
    let (chemin, renommes) =
        noyau::structure::deplacer_et_lister(Path::new(&racine), &element, &parent, position as usize).map_err(texte_erreur)?;
    Ok(Deplacement {
        chemin,
        anciens: renommes.iter().map(|(a, _)| a.clone()).collect(),
        nouveaux: renommes.into_iter().map(|(_, b)| b).collect(),
    })
}

/// Résultat d'un déplacement : nouveau chemin de l'élément, et tous les chemins renommés
/// (`anciens[i]` → `nouveaux[i]` ; un dossier renommé entraîne son contenu).
pub struct Deplacement {
    pub chemin: String,
    pub anciens: Vec<String>,
    pub nouveaux: Vec<String>,
}

/// Renomme un livre, un chapitre ou une scène (titre et nom de fichier). Renvoie le nouveau chemin.
pub fn renommer_element(racine: String, element: String, titre: String) -> Result<String, String> {
    noyau::structure::renommer(Path::new(&racine), &element, &titre).map_err(texte_erreur)
}

/// Change la structure du roman. `propres` : niveaux enregistrés pour le roman (`None` :
/// suivre l'application) ; `avant` / `apres` : niveaux effectifs avant et après, pour
/// réorganiser les dossiers (niveau retiré : son contenu remonte ; niveau ajouté :
/// le contenu est rangé dans un premier regroupement).
pub fn definir_niveaux(racine: String, propres: Option<Vec<String>>, avant: Vec<String>, apres: Vec<String>) -> Result<(), String> {
    noyau::structure::definir_niveaux(Path::new(&racine), propres.as_deref(), &avant, &apres).map_err(texte_erreur)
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

/// Images de `medias/` qui ne sont utilisées nulle part dans le roman.
pub fn medias_inutilises(racine: String) -> Result<Vec<String>, String> {
    noyau::medias_inutilises(Path::new(&racine)).map_err(texte_erreur)
}

/// Octets d'une image du projet (chemin vérifié : il ne peut pas sortir du projet).
pub fn lire_media(racine: String, chemin: String) -> Result<Vec<u8>, String> {
    let complet = noyau::resoudre(Path::new(&racine), &chemin).map_err(texte_erreur)?;
    std::fs::read(complet).map_err(|e| e.to_string())
}
