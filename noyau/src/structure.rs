//! Découpage du manuscrit : livres, chapitres, scènes.
//!
//! Sur le disque :
//! ```text
//! manuscrit/
//!   01-livre-i/            ← un livre : dossier contenant `_livre.md`
//!     _livre.md
//!     01-larrivee/         ← un chapitre : dossier (avec `_chapitre.md`)
//!       _chapitre.md
//!       001-le-quai.md     ← une scène
//!   02-un-chapitre-hors-livre/
//! ```
//! L'ordre vient du numéro en tête de chaque nom. Déplacer un élément renumérote
//! les dossiers concernés, puis met à jour les chemins cités ailleurs dans le roman
//! (chronologie, idées, relations…).

use crate::{
    DOSSIER_MANUSCRIT, Document, Erreur, FICHIER_CHAPITRE, FICHIER_PROJET, InfosProjet, Resultat, ecrire_atomique,
    ecrire_document, entrees_triees, lire_document, prochain_nom, relatif, resoudre, slug,
};
use serde_json::{Map, Value};
use std::fs;
use std::path::{Path, PathBuf};

pub const FICHIER_LIVRE: &str = "_livre.md";

/// Découpage « Chapitre > Scène » (par défaut).
pub const DECOUPAGE_CHAPITRES: &str = "chapitres";
/// Découpage « Livre > Chapitre > Scène ».
pub const DECOUPAGE_LIVRES: &str = "livres";

pub(crate) fn est_livre(dossier: &Path) -> bool {
    dossier.is_dir() && dossier.join(FICHIER_LIVRE).is_file()
}

fn est_scene(f: &Path) -> bool {
    let nom = f.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
    f.is_file() && nom.ends_with(".md") && !nom.starts_with('_')
}

/// Crée un livre à la fin du manuscrit.
pub fn creer_livre(racine: &Path, titre: &str) -> Resultat<String> {
    let dossier = prochain_nom(&racine.join(DOSSIER_MANUSCRIT), titre, "", 2)?;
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
    if !scene && !cible_dossier.join(FICHIER_CHAPITRE).exists() {
        // Chapitre ou livre : le parent est le manuscrit ou un livre.
    } else if !scene {
        return Err(Erreur::Autre("un chapitre se range dans un livre ou à la racine du manuscrit".into()));
    }
    if livre && cible_dossier != racine.join(DOSSIER_MANUSCRIT) {
        return Err(Erreur::Autre("un livre se range à la racine du manuscrit".into()));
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

/// Découpage choisi pour ce roman (`None` : celui de l'application).
pub fn lire_decoupage(racine: &Path) -> Resultat<Option<String>> {
    let infos: InfosProjet = serde_json::from_str(&fs::read_to_string(racine.join(FICHIER_PROJET))?)?;
    Ok(infos.decoupage)
}

/// Change le découpage du roman (`None` : suivre l'application).
/// Passer à « livres » range les chapitres hors livre dans un « Livre I » ;
/// revenir à « chapitres » sort les chapitres de leurs livres (les livres disparaissent).
/// `effectif` : découpage qui s'applique (celui du roman, ou à défaut de l'application).
pub fn definir_decoupage(racine: &Path, decoupage: Option<&str>, effectif: &str) -> Resultat<()> {
    let fichier = racine.join(FICHIER_PROJET);
    let mut j: Value = serde_json::from_str(&fs::read_to_string(&fichier)?)?;
    match decoupage {
        Some(d) => j["decoupage"] = Value::String(d.into()),
        None => {
            if let Some(o) = j.as_object_mut() {
                o.remove("decoupage");
            }
        }
    }
    ecrire_atomique(&fichier, serde_json::to_string_pretty(&j)?.as_bytes())?;

    let manuscrit = racine.join(DOSSIER_MANUSCRIT);
    let racine_enfants = enfants(&manuscrit, false)?;
    let a_des_livres = racine_enfants.iter().any(|p| est_livre(p));
    let hors_livre: Vec<PathBuf> = racine_enfants.iter().filter(|p| !est_livre(p)).cloned().collect();
    let mut renommes: Vec<(String, String)> = vec![];
    if effectif == DECOUPAGE_LIVRES && !a_des_livres && !hors_livre.is_empty() {
        // Un « Livre I » qui reçoit tous les chapitres, tels quels.
        let livre = manuscrit.join("00-livre-i");
        fs::create_dir_all(&livre)?;
        let mut meta = Map::new();
        meta.insert("titre".into(), Value::String("Livre I".into()));
        ecrire_document(racine, &format!("{}/{FICHIER_LIVRE}", relatif(racine, &livre)), &Document { meta, corps: String::new() })?;
        let mut dedans = vec![];
        for c in &hors_livre {
            let cible = livre.join(c.file_name().unwrap());
            fs::rename(c, &cible)?;
            renommes.push((relatif(racine, c), relatif(racine, &cible)));
            dedans.push(cible);
        }
        renumeroter(racine, &livre, &dedans, false, &mut renommes)?;
        renumeroter(racine, &manuscrit, &[livre.clone()], false, &mut renommes)?;
    } else if effectif == DECOUPAGE_CHAPITRES && a_des_livres {
        // Chaque livre est remplacé par ses chapitres, dans l'ordre.
        let mut ordre = vec![];
        let mut n = 0;
        for e in racine_enfants {
            if est_livre(&e) {
                for c in enfants(&e, false)? {
                    n += 1;
                    let nom = c.file_name().unwrap().to_string_lossy().into_owned();
                    let mut cible = manuscrit.join(format!("{}-{}", 9000 + n, sans_numero(&nom)));
                    while cible.exists() {
                        n += 1;
                        cible = manuscrit.join(format!("{}-{}", 9000 + n, sans_numero(&nom)));
                    }
                    fs::rename(&c, &cible)?;
                    renommes.push((relatif(racine, &c), relatif(racine, &cible)));
                    ordre.push(cible);
                }
                fs::remove_dir_all(&e)?;
            } else {
                ordre.push(e);
            }
        }
        renumeroter(racine, &manuscrit, &ordre, false, &mut renommes)?;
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
        definir_decoupage(&r, Some(DECOUPAGE_LIVRES), DECOUPAGE_LIVRES).unwrap();
        assert_eq!(lire_decoupage(&r).unwrap().as_deref(), Some(DECOUPAGE_LIVRES));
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
        definir_decoupage(&r, None, DECOUPAGE_CHAPITRES).unwrap();
        let p = ouvrir_projet(&r).unwrap();
        assert!(p.livres.is_empty());
        assert_eq!(
            p.chapitres.iter().map(|c| c.chemin.as_str()).collect::<Vec<_>>(),
            ["manuscrit/01-prologue", "manuscrit/02-premier-chapitre", "manuscrit/03-deux"]
        );
    }
}
