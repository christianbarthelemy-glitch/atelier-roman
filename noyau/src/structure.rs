//! Structure du manuscrit : regroupements (livres, parties, tomes… à autant de
//! niveaux que l'auteur le souhaite), chapitres, scènes.
//!
//! Sur le disque (exemple Livre > Chapitre > Scène) :
//! ```text
//! manuscrit/
//!   01-livre-i/            ← un livre : dossier contenant `_livre.md`
//!     _livre.md
//!     01-larrivee/         ← un chapitre : dossier (avec `_chapitre.md`)
//!       _chapitre.md
//!       001-le-quai.md     ← une scène
//!   02-un-chapitre-hors-livre/
//! ```
//! Un regroupement est un dossier qui contient `_livre.md`, quel que soit le nom
//! de son niveau (Livre, Partie, Tome…) ; il peut contenir d'autres regroupements.
//! L'ordre vient du numéro en tête de chaque nom. Déplacer un élément renumérote
//! les dossiers concernés, puis met à jour les chemins cités ailleurs dans le roman
//! (chronologie, idées, relations…).

use crate::{
    DOSSIER_MANUSCRIT, Document, Erreur, FICHIER_CHAPITRE, FICHIER_PROJET, Resultat, ecrire_atomique,
    ecrire_document, entrees_triees, lire_document, prochain_nom, relatif, resoudre, slug,
};
use serde_json::{Map, Value};
use std::fs;
use std::path::{Path, PathBuf};

pub const FICHIER_LIVRE: &str = "_livre.md";


pub(crate) fn est_livre(dossier: &Path) -> bool {
    dossier.is_dir() && dossier.join(FICHIER_LIVRE).is_file()
}

fn est_scene(f: &Path) -> bool {
    let nom = f.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
    f.is_file() && nom.ends_with(".md") && !nom.starts_with('_')
}

/// Crée un regroupement (livre, partie…) à la fin du manuscrit.
pub fn creer_livre(racine: &Path, titre: &str) -> Resultat<String> {
    creer_livre_dans(racine, "", titre)
}

/// Crée un regroupement à la fin d'un autre (`parent` = son chemin) ou du manuscrit (`parent` vide).
pub fn creer_livre_dans(racine: &Path, parent: &str, titre: &str) -> Resultat<String> {
    let dossier_parent = if parent.is_empty() { racine.join(DOSSIER_MANUSCRIT) } else { resoudre(racine, parent)? };
    if !parent.is_empty() && !est_livre(&dossier_parent) {
        return Err(Erreur::Autre("un regroupement se range dans un autre ou à la racine du manuscrit".into()));
    }
    let dossier = prochain_nom(&dossier_parent, titre, "", 2)?;
    fs::create_dir_all(&dossier)?;
    let mut meta = Map::new();
    meta.insert("titre".into(), Value::String(titre.into()));
    let chemin = relatif(racine, &dossier);
    ecrire_document(racine, &format!("{chemin}/{FICHIER_LIVRE}"), &Document { meta, corps: String::new() })?;
    Ok(chemin)
}

/// Crée un chapitre à la fin d'un livre (`parent` = chemin du livre) ou du manuscrit (`parent` vide).
pub fn creer_chapitre_dans(racine: &Path, parent: &str, titre: &str) -> Resultat<String> {
    let dossier_parent = if parent.is_empty() { racine.join(DOSSIER_MANUSCRIT) } else { resoudre(racine, parent)? };
    let dossier = prochain_nom(&dossier_parent, titre, "", 2)?;
    fs::create_dir_all(&dossier)?;
    let mut meta = Map::new();
    meta.insert("titre".into(), Value::String(titre.into()));
    let chemin = relatif(racine, &dossier);
    ecrire_document(racine, &format!("{chemin}/{FICHIER_CHAPITRE}"), &Document { meta, corps: String::new() })?;
    Ok(chemin)
}

/// Nom sans le numéro de tête : `03-le-quai.md` → `le-quai.md`.
fn sans_numero(nom: &str) -> &str {
    match nom.split_once('-') {
        Some((n, reste)) if !n.is_empty() && n.chars().all(|c| c.is_ascii_digit()) => reste,
        _ => nom,
    }
}

/// Enfants ordonnés d'un conteneur : scènes d'un chapitre, ou chapitres/livres d'un livre ou du manuscrit.
fn enfants(dossier: &Path, scenes: bool) -> Resultat<Vec<PathBuf>> {
    Ok(entrees_triees(dossier)?.into_iter().filter(|p| if scenes { est_scene(p) } else { p.is_dir() }).collect())
}

/// Renomme les enfants d'un conteneur dans l'ordre donné (`01-…`, `02-…`) et note les
/// renommages (ancien chemin relatif → nouveau) dans `renommes`.
fn renumeroter(racine: &Path, dossier: &Path, ordre: &[PathBuf], scenes: bool, renommes: &mut Vec<(String, String)>) -> Resultat<()> {
    let largeur = if scenes { 3 } else { 2 };
    let cibles: Vec<PathBuf> = ordre
        .iter()
        .enumerate()
        .map(|(i, p)| {
            let nom = p.file_name().unwrap().to_string_lossy().into_owned();
            dossier.join(format!("{:0largeur$}-{}", i + 1, sans_numero(&nom), largeur = largeur))
        })
        .collect();
    // En deux temps (noms provisoires puis définitifs) : deux éléments peuvent échanger leurs numéros.
    let mut provisoires = vec![];
    for (i, (p, c)) in ordre.iter().zip(&cibles).enumerate() {
        if p == c {
            provisoires.push(None);
            continue;
        }
        let tmp = dossier.join(format!(".deplacement-{i}"));
        fs::rename(p, &tmp)?;
        provisoires.push(Some(tmp));
    }
    for ((p, c), tmp) in ordre.iter().zip(&cibles).zip(provisoires) {
        if let Some(tmp) = tmp {
            fs::rename(&tmp, c)?;
            renommes.push((relatif(racine, p), relatif(racine, c)));
        }
    }
    Ok(())
}

/// Déplace une scène (dans un chapitre), un chapitre (dans un livre ou à la racine du
/// manuscrit, `parent` vide) ou un livre (à la racine) à la position donnée parmi les
/// éléments de même genre du parent. Renvoie le nouveau chemin de l'élément.
pub fn deplacer(racine: &Path, element: &str, parent: &str, position: usize) -> Resultat<String> {
    deplacer_et_lister(racine, element, parent, position).map(|(c, _)| c)
}

/// Comme [`deplacer`], et renvoie aussi tous les renommages (ancien chemin → nouveau ;
/// un dossier renommé entraîne son contenu).
pub fn deplacer_et_lister(racine: &Path, element: &str, parent: &str, position: usize) -> Resultat<(String, Vec<(String, String)>)> {
    let source = resoudre(racine, element)?;
    if !source.exists() {
        return Err(Erreur::Autre(format!("« {element} » n'existe plus")));
    }
    let scene = est_scene(&source);
    let livre = est_livre(&source);
    let mut cible_dossier = if parent.is_empty() { racine.join(DOSSIER_MANUSCRIT) } else { resoudre(racine, parent)? };
    if !scene && cible_dossier.starts_with(&source) {
        return Err(Erreur::Autre("un élément ne peut pas aller à l'intérieur de lui-même".into()));
    }
    if scene && (cible_dossier == racine.join(DOSSIER_MANUSCRIT) || est_livre(&cible_dossier)) {
        return Err(Erreur::Autre("une scène se range dans un chapitre".into()));
    }
    // Chapitre ou regroupement : le parent est le manuscrit ou un regroupement.
    if !scene && cible_dossier != racine.join(DOSSIER_MANUSCRIT) && !est_livre(&cible_dossier) {
        return Err(Erreur::Autre(if livre {
            "un regroupement se range dans un autre ou à la racine du manuscrit".into()
        } else {
            "un chapitre se range dans un regroupement ou à la racine du manuscrit".into()
        }));
    }

    let mut renommes: Vec<(String, String)> = vec![];
    let ancien_parent = source.parent().unwrap().to_path_buf();
    let nom = source.file_name().unwrap().to_string_lossy().into_owned();
    // 1. Si le parent change : on l'amène dans le nouveau parent sous un nom provisoire libre.
    let mut courant = source.clone();
    if ancien_parent != cible_dossier {
        let mut arrivee = cible_dossier.join(format!("00-{}", sans_numero(&nom)));
        let mut n = 2;
        while arrivee.exists() {
            arrivee = cible_dossier.join(format!("00-{}-{n}", sans_numero(&nom).trim_end_matches(".md"))
                + if scene { ".md" } else { "" });
            n += 1;
        }
        fs::rename(&source, &arrivee)?;
        renommes.push((relatif(racine, &source), relatif(racine, &arrivee)));
        courant = arrivee;
        // L'ancien parent est renuméroté sans trou ; le parent cible peut en faire partie
        // (chapitre qui entre dans un livre voisin) : on suit son nouveau nom.
        let avant = renommes.len();
        let restants = enfants(&ancien_parent, scene)?;
        renumeroter(racine, &ancien_parent, &restants, scene, &mut renommes)?;
        for (a, n) in renommes[avant..].to_vec() {
            let (a, n) = (racine.join(&a), racine.join(&n));
            if let Ok(reste) = cible_dossier.strip_prefix(&a) {
                cible_dossier = n.join(reste);
            }
            if let Ok(reste) = courant.strip_prefix(&a) {
                courant = n.join(reste);
            }
        }
        let arrivee_rel = relatif(racine, &courant);
        if let Some(e) = renommes.iter_mut().find(|(a, _)| *a == relatif(racine, &source)) {
            e.1 = arrivee_rel;
        }
    }
    // 2. Ordre voulu dans le parent cible.
    let mut ordre: Vec<PathBuf> = enfants(&cible_dossier, scene)?.into_iter().filter(|p| p != &courant).collect();
    let position = position.min(ordre.len());
    ordre.insert(position, courant.clone());
    let avant = renommes.len();
    renumeroter(racine, &cible_dossier, &ordre, scene, &mut renommes)?;
    let mut final_ = relatif(racine, &courant);
    for (a, n) in &renommes[avant..] {
        if *a == final_ {
            final_ = n.clone();
        }
    }
    let renommes = composer(&renommes);
    mettre_a_jour_references(racine, &renommes)?;
    Ok((final_, renommes))
}

/// Enchaîne les renommages successifs : a→b puis b→c donne a→c.
fn composer(renommes: &[(String, String)]) -> Vec<(String, String)> {
    let mut sortie: Vec<(String, String)> = vec![];
    for (a, b) in renommes {
        if let Some(e) = sortie.iter_mut().find(|(_, n)| n == a) {
            e.1 = b.clone();
        } else {
            sortie.push((a.clone(), b.clone()));
        }
    }
    sortie.retain(|(a, b)| a != b);
    sortie
}

/// Remplace les anciens chemins par les nouveaux dans les fichiers texte du roman.
/// Un dossier renommé entraîne tout ce qu'il contient (`ancien/` → `nouveau/`).
fn mettre_a_jour_references(racine: &Path, renommes: &[(String, String)]) -> Resultat<()> {
    if renommes.is_empty() {
        return Ok(());
    }
    fn parcourir(d: &Path, sortie: &mut Vec<PathBuf>) -> Resultat<()> {
        for e in fs::read_dir(d)? {
            let p = e?.path();
            let nom = p.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
            if nom.starts_with('.') || nom == crate::DOSSIER_MEDIAS {
                continue;
            }
            if p.is_dir() {
                parcourir(&p, sortie)?;
            } else if matches!(p.extension().and_then(|e| e.to_str()), Some("md" | "json")) && nom != FICHIER_PROJET {
                sortie.push(p);
            }
        }
        Ok(())
    }
    let mut fichiers = vec![];
    parcourir(racine, &mut fichiers)?;
    // Jetons intermédiaires : deux chemins peuvent s'échanger.
    let jeton = |i: usize| format!("\u{1}{i}\u{1}");
    for f in fichiers {
        let Ok(texte) = fs::read_to_string(&f) else { continue };
        let mut t = texte.clone();
        for (i, (a, _)) in renommes.iter().enumerate() {
            if a.ends_with(".md") {
                t = t.replace(a.as_str(), &jeton(i));
            } else {
                t = t.replace(&format!("{a}/"), &format!("{}/", jeton(i)));
            }
        }
        for (i, (_, b)) in renommes.iter().enumerate() {
            t = t.replace(&jeton(i), b);
        }
        if t != texte {
            ecrire_atomique(&f, t.as_bytes())?;
        }
    }
    Ok(())
}

/// Change le titre d'un livre, d'un chapitre ou d'une scène, et le nom de son fichier
/// (le numéro d'ordre est gardé). Renvoie le nouveau chemin.
pub fn renommer(racine: &Path, element: &str, titre: &str) -> Resultat<String> {
    let source = resoudre(racine, element)?;
    let scene = est_scene(&source);
    let fichier_meta = if scene {
        element.to_string()
    } else if est_livre(&source) {
        format!("{element}/{FICHIER_LIVRE}")
    } else {
        format!("{element}/{FICHIER_CHAPITRE}")
    };
    let mut doc = if resoudre(racine, &fichier_meta)?.exists() { lire_document(racine, &fichier_meta)? } else { Document::default() };
    doc.meta.insert("titre".into(), Value::String(titre.into()));
    ecrire_document(racine, &fichier_meta, &doc)?;
    let nom = source.file_name().unwrap().to_string_lossy().into_owned();
    let numero = nom.split_once('-').map(|(n, _)| n).filter(|n| n.chars().all(|c| c.is_ascii_digit())).unwrap_or("00");
    let mut cible = source.with_file_name(format!("{numero}-{}{}", slug(titre), if scene { ".md" } else { "" }));
    let mut n = 2;
    while cible != source && cible.exists() {
        cible = source.with_file_name(format!("{numero}-{}-{n}{}", slug(titre), if scene { ".md" } else { "" }));
        n += 1;
    }
    if cible == source {
        return Ok(element.to_string());
    }
    fs::rename(&source, &cible)?;
    let nouveau = relatif(racine, &cible);
    mettre_a_jour_references(racine, &[(element.to_string(), nouveau.clone())])?;
    Ok(nouveau)
}

/// Regroupements à une profondeur donnée (0 : racine du manuscrit), dans l'ordre.
fn regroupements_a(racine: &Path, profondeur: usize) -> Resultat<Vec<PathBuf>> {
    let mut niveau = vec![racine.join(DOSSIER_MANUSCRIT)];
    for _ in 0..=profondeur {
        let mut suivant = vec![];
        for d in &niveau {
            suivant.extend(enfants(d, false)?.into_iter().filter(|p| est_livre(p)));
        }
        niveau = suivant;
    }
    Ok(niveau)
}

/// Conteneurs à une profondeur : le manuscrit (0), ou les regroupements de profondeur - 1.
fn conteneurs_a(racine: &Path, profondeur: usize) -> Resultat<Vec<PathBuf>> {
    if profondeur == 0 { Ok(vec![racine.join(DOSSIER_MANUSCRIT)]) } else { regroupements_a(racine, profondeur - 1) }
}

/// Supprime un regroupement : son contenu prend sa place, dans le même ordre.
fn dissoudre(racine: &Path, groupe: &Path, renommes: &mut Vec<(String, String)>) -> Resultat<()> {
    let parent = groupe.parent().unwrap().to_path_buf();
    let mut ordre = vec![];
    let mut n = 0;
    for e in enfants(&parent, false)? {
        if &e != groupe {
            ordre.push(e);
            continue;
        }
        for c in enfants(groupe, false)? {
            n += 1;
            let nom = c.file_name().unwrap().to_string_lossy().into_owned();
            let mut cible = parent.join(format!("{}-{}", 9000 + n, sans_numero(&nom)));
            while cible.exists() {
                n += 1;
                cible = parent.join(format!("{}-{}", 9000 + n, sans_numero(&nom)));
            }
            fs::rename(&c, &cible)?;
            renommes.push((relatif(racine, &c), relatif(racine, &cible)));
            ordre.push(cible);
        }
        fs::remove_dir_all(groupe)?;
    }
    renumeroter(racine, &parent, &ordre, false, renommes)
}

/// Range tout le contenu d'un conteneur dans un nouveau regroupement « {nom} I ».
fn envelopper(racine: &Path, conteneur: &Path, nom: &str, renommes: &mut Vec<(String, String)>) -> Resultat<()> {
    let contenu = enfants(conteneur, false)?;
    if contenu.is_empty() {
        return Ok(());
    }
    let titre = format!("{nom} I");
    let mut groupe = conteneur.join(format!("00-{}", slug(&titre)));
    let mut n = 2;
    while groupe.exists() {
        groupe = conteneur.join(format!("00-{}-{n}", slug(&titre)));
        n += 1;
    }
    fs::create_dir_all(&groupe)?;
    let mut meta = Map::new();
    meta.insert("titre".into(), Value::String(titre));
    ecrire_document(racine, &format!("{}/{FICHIER_LIVRE}", relatif(racine, &groupe)), &Document { meta, corps: String::new() })?;
    let mut dedans = vec![];
    for c in &contenu {
        let cible = groupe.join(c.file_name().unwrap());
        fs::rename(c, &cible)?;
        renommes.push((relatif(racine, c), relatif(racine, &cible)));
        dedans.push(cible);
    }
    renumeroter(racine, &groupe, &dedans, false, renommes)?;
    renumeroter(racine, conteneur, &[groupe], false, renommes)
}

/// Change la structure du roman. `propres` : niveaux enregistrés pour ce roman
/// (`None` : suivre l'application). `avant` et `apres` : niveaux effectifs, avant
/// et après le changement, pour réorganiser les dossiers :
/// - un niveau qui disparaît (absent de `apres`) : ses regroupements sont supprimés
///   et leur contenu prend leur place ;
/// - un niveau qui apparaît : à sa profondeur, tout le contenu est rangé dans un
///   premier regroupement (« Partie I »…), que l'auteur peut renommer.
/// Les niveaux sont reconnus par leur nom (sans tenir compte des majuscules).
pub fn definir_niveaux(racine: &Path, propres: Option<&[String]>, avant: &[String], apres: &[String]) -> Resultat<()> {
    let fichier = racine.join(FICHIER_PROJET);
    let mut j: Value = serde_json::from_str(&fs::read_to_string(&fichier)?)?;
    if let Some(o) = j.as_object_mut() {
        o.remove("decoupage");
        match propres {
            Some(n) => {
                o.insert("niveaux".into(), serde_json::to_value(n)?);
            }
            None => {
                o.remove("niveaux");
            }
        }
    }
    ecrire_atomique(&fichier, serde_json::to_string_pretty(&j)?.as_bytes())?;

    let cle = |n: &String| n.trim().to_lowercase();
    let mut renommes: Vec<(String, String)> = vec![];
    // 1. Niveaux supprimés, du plus profond au plus haut.
    let mut courants: Vec<String> = avant.to_vec();
    for i in (0..avant.len()).rev() {
        if apres.iter().any(|n| cle(n) == cle(&avant[i])) {
            continue;
        }
        // Liste prise une fois : le contenu d'un regroupement dissous remonte d'un
        // niveau et ne doit pas être dissous à son tour. Les chemins des suivants
        // changent quand leurs voisins sont renumérotés : on les suit.
        let mut restants: std::collections::VecDeque<PathBuf> = regroupements_a(racine, i)?.into();
        while let Some(g) = restants.pop_front() {
            let debut = renommes.len();
            dissoudre(racine, &g, &mut renommes)?;
            for (a, n) in renommes[debut..].to_vec() {
                let (a, n) = (racine.join(&a), racine.join(&n));
                for r in restants.iter_mut() {
                    if let Ok(reste) = r.strip_prefix(&a) {
                        *r = n.join(reste);
                    }
                }
            }
        }
        courants.remove(i);
    }
    // 2. Niveaux ajoutés, du plus haut au plus profond.
    for (i, nom) in apres.iter().enumerate() {
        if courants.iter().any(|n| cle(n) == cle(nom)) {
            continue;
        }
        let mut k = 0;
        loop {
            let conteneurs = conteneurs_a(racine, i)?;
            let Some(c) = conteneurs.get(k) else { break };
            envelopper(racine, c, nom, &mut renommes)?;
            k += 1;
        }
        courants.insert(i.min(courants.len()), nom.clone());
    }
    mettre_a_jour_references(racine, &composer(&renommes))?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{creer_projet, creer_scene, ouvrir_projet};

    fn titres(racine: &Path) -> Vec<String> {
        let p = ouvrir_projet(racine).unwrap();
        p.chapitres
            .iter()
            .map(|c| {
                let livre = c.livre.as_ref().map(|l| format!("{l}|")).unwrap_or_default();
                format!("{livre}{}:{}", c.chemin, c.scenes.iter().map(|s| s.titre.clone()).collect::<Vec<_>>().join(","))
            })
            .collect()
    }

    #[test]
    fn deplacer_des_scenes_et_des_chapitres() {
        let tmp = tempfile::tempdir().unwrap();
        let r = tmp.path().join("R");
        creer_projet(&r, "R").unwrap();
        let c1 = "manuscrit/01-premier-chapitre";
        let c2 = creer_chapitre_dans(&r, "", "Deuxième").unwrap();
        let a = format!("{c1}/001-premiere-scene.md");
        let b = creer_scene(&r, c1, "B").unwrap();
        let c = creer_scene(&r, &c2, "C").unwrap();
        // Une idée cite la scène B.
        fs::create_dir_all(r.join("idees")).unwrap();
        fs::write(r.join("idees/i.md"), format!("---\nscene: {b}\n---\n")).unwrap();

        // B avant A, dans le même chapitre.
        let nb = deplacer(&r, &b, c1, 0).unwrap();
        assert_eq!(nb, format!("{c1}/001-b.md"));
        assert_eq!(titres(&r), [format!("{c1}:B,Première scène"), format!("{c2}:C")]);
        assert!(fs::read_to_string(r.join("idees/i.md")).unwrap().contains(&nb));

        // A va dans le chapitre 2, après C.
        let na = deplacer(&r, &format!("{c1}/002-premiere-scene.md"), &c2, 5).unwrap();
        assert_eq!(na, format!("{c2}/002-premiere-scene.md"));
        assert_eq!(titres(&r), [format!("{c1}:B"), format!("{c2}:C,Première scène")]);
        let _ = (a, c);

        // Le chapitre 2 passe en premier : les chemins des scènes suivent.
        let nc2 = deplacer(&r, &c2, "", 0).unwrap();
        assert_eq!(nc2, "manuscrit/01-deuxieme");
        assert_eq!(titres(&r), ["manuscrit/01-deuxieme:C,Première scène", "manuscrit/02-premier-chapitre:B"]);
        assert!(fs::read_to_string(r.join("idees/i.md")).unwrap().contains("manuscrit/02-premier-chapitre/001-b.md"));

        // Une scène ne va pas à la racine du manuscrit.
        assert!(deplacer(&r, "manuscrit/02-premier-chapitre/001-b.md", "", 0).is_err());
    }

    #[test]
    fn livres_et_decoupage() {
        let tmp = tempfile::tempdir().unwrap();
        let r = tmp.path().join("R");
        creer_projet(&r, "R").unwrap();
        creer_chapitre_dans(&r, "", "Deux").unwrap();
        // Passage à « Livre > Chapitre > Scène » : les chapitres vont dans « Livre I ».
        let livres = vec!["Livre".to_string()];
        definir_niveaux(&r, Some(&livres), &[], &livres).unwrap();
        assert_eq!(ouvrir_projet(&r).unwrap().infos.niveaux_du_roman(), Some(livres.clone()));
        let p = ouvrir_projet(&r).unwrap();
        assert_eq!(p.livres.iter().map(|l| l.titre.as_str()).collect::<Vec<_>>(), ["Livre I"]);
        assert_eq!(
            p.chapitres.iter().map(|c| c.chemin.as_str()).collect::<Vec<_>>(),
            ["manuscrit/01-livre-i/01-premier-chapitre", "manuscrit/01-livre-i/02-deux"]
        );
        // Un second livre, un chapitre déplacé dedans.
        let l2 = creer_livre(&r, "Livre II").unwrap();
        deplacer(&r, "manuscrit/01-livre-i/02-deux", &l2, 0).unwrap();
        assert_eq!(
            titres(&r),
            ["manuscrit/01-livre-i|manuscrit/01-livre-i/01-premier-chapitre:Première scène", "manuscrit/02-livre-ii|manuscrit/02-livre-ii/01-deux:"]
        );
        // Un chapitre hors livre placé avant un livre entre dans ce livre (qui change de numéro).
        let hors = creer_chapitre_dans(&r, "", "Prologue").unwrap();
        deplacer(&r, &hors, "", 0).unwrap();
        let p = ouvrir_projet(&r).unwrap();
        assert_eq!(p.chapitres[0].chemin, "manuscrit/01-prologue");
        let l1 = p.livres[0].chemin.clone();
        assert_eq!(l1, "manuscrit/02-livre-i");
        let n = deplacer(&r, "manuscrit/01-prologue", &l1, 0).unwrap();
        assert_eq!(n, "manuscrit/01-livre-i/01-prologue");
        let p = ouvrir_projet(&r).unwrap();
        assert_eq!(p.livres.iter().map(|l| l.chemin.as_str()).collect::<Vec<_>>(), ["manuscrit/01-livre-i", "manuscrit/02-livre-ii"]);
        assert_eq!(p.chapitres[0].livre.as_deref(), Some("manuscrit/01-livre-i"));
        let l2 = "manuscrit/02-livre-ii".to_string();
        // Renommer un livre.
        let n = renommer(&r, &l2, "Livre III").unwrap();
        assert_eq!(n, "manuscrit/02-livre-iii");
        assert_eq!(ouvrir_projet(&r).unwrap().livres[1].titre, "Livre III");
        // Retour à « Chapitre > Scène » : les livres disparaissent, l'ordre est gardé.
        definir_niveaux(&r, None, &livres, &[]).unwrap();
        let p = ouvrir_projet(&r).unwrap();
        assert!(p.livres.is_empty());
        assert_eq!(
            p.chapitres.iter().map(|c| c.chemin.as_str()).collect::<Vec<_>>(),
            ["manuscrit/01-prologue", "manuscrit/02-premier-chapitre", "manuscrit/03-deux"]
        );
    }

    #[test]
    fn structures_a_plusieurs_niveaux() {
        let tmp = tempfile::tempdir().unwrap();
        let r = tmp.path().join("R");
        creer_projet(&r, "R").unwrap();
        creer_chapitre_dans(&r, "", "Deux").unwrap();
        let v = |n: &[&str]| n.iter().map(|s| s.to_string()).collect::<Vec<_>>();
        let chemins = |r: &Path| {
            let p = ouvrir_projet(r).unwrap();
            (
                p.livres.iter().map(|l| format!("{}@{}", l.titre, l.niveau)).collect::<Vec<_>>(),
                p.chapitres.iter().map(|c| c.chemin.clone()).collect::<Vec<_>>(),
            )
        };
        // Chapitre > Scène → Tome > Partie > Chapitre > Scène.
        definir_niveaux(&r, Some(&v(&["Tome", "Partie"])), &[], &v(&["Tome", "Partie"])).unwrap();
        let (l, c) = chemins(&r);
        assert_eq!(l, ["Tome I@0", "Partie I@1"]);
        assert_eq!(c, ["manuscrit/01-tome-i/01-partie-i/01-premier-chapitre", "manuscrit/01-tome-i/01-partie-i/02-deux"]);
        // Une seconde partie dans le tome, et un chapitre déplacé dedans.
        let p2 = creer_livre_dans(&r, "manuscrit/01-tome-i", "Partie II").unwrap();
        assert_eq!(p2, "manuscrit/01-tome-i/02-partie-ii");
        deplacer(&r, "manuscrit/01-tome-i/01-partie-i/02-deux", &p2, 0).unwrap();
        // Une partie déplacée à la racine, avant le tome.
        let n = deplacer(&r, &p2, "", 0).unwrap();
        assert_eq!(n, "manuscrit/01-partie-ii");
        let (l, c) = chemins(&r);
        assert_eq!(l, ["Partie II@0", "Tome I@0", "Partie I@1"]);
        assert_eq!(c, ["manuscrit/01-partie-ii/01-deux", "manuscrit/02-tome-i/01-partie-i/01-premier-chapitre"]);
        // Un regroupement ne va pas dans un chapitre.
        assert!(deplacer(&r, "manuscrit/01-partie-ii", "manuscrit/02-tome-i/01-partie-i/01-premier-chapitre", 0).is_err());
        // Retour en arrière pour la partie, puis on retire le niveau « Tome ».
        deplacer(&r, "manuscrit/01-partie-ii", "manuscrit/02-tome-i", 1).unwrap();
        definir_niveaux(&r, Some(&v(&["Partie"])), &v(&["Tome", "Partie"]), &v(&["Partie"])).unwrap();
        let (l, c) = chemins(&r);
        assert_eq!(l, ["Partie I@0", "Partie II@0"]);
        assert_eq!(c, ["manuscrit/01-partie-i/01-premier-chapitre", "manuscrit/02-partie-ii/01-deux"]);
        // Partie > Livre : chaque partie reçoit un « Livre I ».
        definir_niveaux(&r, Some(&v(&["Partie", "Livre"])), &v(&["Partie"]), &v(&["Partie", "Livre"])).unwrap();
        let (l, c) = chemins(&r);
        assert_eq!(l, ["Partie I@0", "Livre I@1", "Partie II@0", "Livre I@1"]);
        assert_eq!(c, ["manuscrit/01-partie-i/01-livre-i/01-premier-chapitre", "manuscrit/02-partie-ii/01-livre-i/01-deux"]);
        // Tout retirer.
        definir_niveaux(&r, None, &v(&["Partie", "Livre"]), &[]).unwrap();
        let (l, c) = chemins(&r);
        assert!(l.is_empty());
        assert_eq!(c, ["manuscrit/01-premier-chapitre", "manuscrit/02-deux"]);
        assert_eq!(ouvrir_projet(&r).unwrap().infos.niveaux_du_roman(), None);
    }
}
