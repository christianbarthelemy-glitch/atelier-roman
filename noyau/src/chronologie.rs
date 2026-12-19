//! Chronologie du récit : événements (`chronologie/*.md`), scènes datées
//! (champ `date` de l'en-tête) et dates des fiches (champs de type date).
//!
//! Les dates sont du texte libre, affiché tel quel. Pour les ranger, on en tire
//! une suite de nombres : `1892-03-14 08h30` → [1892, 3, 14, 8, 30].
//! `14/03/1892` est compris comme jour/mois/année. Une date commençant par `-`
//! (ex. `-52`) est avant l'an 1. « Jour 3 » ou « An 12 » fonctionnent aussi.
//! Les mois et les saisons écrits en toutes lettres sont compris : « 14 mars 1892 »
//! → [1892, 3, 14], « printemps 1912 » → [1912, 4], « vers 1908 » → [1908].

use crate::{
    analyser_document, ecrire_document, entrees_triees, relatif, resoudre, slug, texte_meta, Document, Projet,
    Resultat,
};
use serde::Serialize;
use serde_json::{Map, Value};
use std::cmp::Ordering;
use std::collections::HashMap;
use std::fs;
use std::path::Path;

pub const DOSSIER_CHRONOLOGIE: &str = "chronologie";

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct Evenement {
    /// Fichier d'où vient l'élément (événement, scène ou fiche).
    pub chemin: String,
    /// `evenement`, `scene` ou `fiche`.
    pub genre: String,
    pub titre: String,
    /// Date telle que saisie ; vide si l'événement n'est pas encore daté.
    pub date: String,
    pub fin: Option<String>,
    /// Fiches liées (personnages, lieux…), par leur chemin.
    pub fiches: Vec<String>,
    /// Précision : chapitre de la scène, champ de la fiche…
    pub detail: String,
    /// Début du texte (événements) : quelques lignes.
    pub resume: String,
}

/// Mois (1 à 12) d'un mot : nom de mois (« mars », « févr. »), de saison
/// (printemps = avril, été = juillet, automne = octobre, hiver = janvier) ou de
/// moment de l'année (début = février, milieu = juin, fin = novembre).
fn mois_en_lettres(texte: &str) -> Option<i64> {
    let sans_accents: String = texte
        .to_lowercase()
        .chars()
        .map(|c| match c {
            'é' | 'è' | 'ê' | 'ë' => 'e',
            'û' | 'ù' | 'ü' => 'u',
            'â' | 'à' => 'a',
            'ô' => 'o',
            'î' | 'ï' => 'i',
            autre => autre,
        })
        .collect();
    let mots: Vec<&str> = sans_accents.split(|c: char| !c.is_alphabetic()).filter(|m| !m.is_empty()).collect();
    const MOIS: [(&str, i64); 19] = [
        ("janvier", 1), ("janv", 1), ("fevrier", 2), ("fevr", 2), ("fev", 2), ("mars", 3), ("avril", 4), ("avr", 4),
        ("mai", 5), ("juin", 6), ("juillet", 7), ("juil", 7), ("aout", 8), ("septembre", 9), ("sept", 9),
        ("octobre", 10), ("oct", 10), ("novembre", 11), ("decembre", 12),
    ];
    const AUTRES: [(&str, i64); 9] = [
        ("nov", 11), ("dec", 12), ("printemps", 4), ("ete", 7), ("automne", 10), ("hiver", 1), ("debut", 2),
        ("milieu", 6), ("fin", 11),
    ];
    // Un vrai mois l'emporte sur « début » ou « fin » (« fin août 1914 » → août).
    let chercher = |liste: &[(&str, i64)]| mots.iter().find_map(|m| liste.iter().find(|(n, _)| n == m).map(|(_, v)| *v));
    chercher(&MOIS).or_else(|| chercher(&AUTRES))
}

/// Suite de nombres qui sert à ranger une date libre.
pub fn cle_date(date: &str) -> Vec<i64> {
    let t = date.trim();
    let mut nombres: Vec<i64> = vec![];
    let mut courant = String::new();
    for c in t.chars().chain(std::iter::once(' ')) {
        if c.is_ascii_digit() {
            courant.push(c);
        } else if !courant.is_empty() {
            nombres.push(courant.parse().unwrap_or(i64::MAX));
            courant.clear();
        }
    }
    // JJ/MM/AAAA (ou JJ.MM.AAAA) → AAAA, MM, JJ.
    let jma = {
        let b = t.as_bytes();
        let sep = |i: usize| b.get(i).is_some_and(|c| *c == b'/' || *c == b'.');
        nombres.len() >= 3 && (sep(1) || sep(2)) && (sep(3) || sep(4) || sep(5)) && nombres[2] > 31
    };
    if jma {
        nombres.swap(0, 2);
    }
    // Mois ou saison en toutes lettres : « 14 mars 1892 », « printemps 1912 ».
    if !jma
        && let Some(mois) = mois_en_lettres(t)
        && let Some(i) = nombres.iter().position(|n| *n > 31)
    {
        let jour = nombres.iter().enumerate().find(|(j, n)| *j != i && **n >= 1 && **n <= 31).map(|(_, n)| *n);
        let mut v = vec![nombres[i], mois];
        v.extend(jour);
        nombres = v;
    }
    if t.starts_with('-') {
        if let Some(a) = nombres.first_mut() {
            *a = -*a;
        }
    }
    nombres
}

/// Range deux dates libres ; les éléments sans date vont à la fin.
pub fn comparer_dates(a: &str, b: &str) -> Ordering {
    let (ca, cb) = (cle_date(a), cle_date(b));
    match (ca.is_empty(), cb.is_empty()) {
        (true, true) => Ordering::Equal,
        (true, false) => Ordering::Greater,
        (false, true) => Ordering::Less,
        _ => ca.cmp(&cb),
    }
}

fn liste_textes(meta: &Map<String, Value>, cle: &str) -> Vec<String> {
    match meta.get(cle) {
        Some(Value::Array(v)) => v.iter().filter_map(|x| x.as_str()).filter(|s| !s.is_empty()).map(String::from).collect(),
        Some(Value::String(s)) if !s.is_empty() => vec![s.clone()],
        _ => vec![],
    }
}

fn resume(corps: &str) -> String {
    let texte: String = corps.split_whitespace().collect::<Vec<_>>().join(" ");
    if texte.chars().count() <= 240 {
        texte
    } else {
        let mut r: String = texte.chars().take(240).collect();
        if let Some(i) = r.rfind(' ') {
            r.truncate(i);
        }
        r + "…"
    }
}

/// Vrai si une époque commence par une date : « 1968 », « -52 », « 2028-05 »,
/// mais pas « à 60 ans ».
fn est_datable(e: &str) -> bool {
    let e = e.strip_prefix('-').unwrap_or(e);
    e.chars().next().is_some_and(|c| c.is_ascii_digit())
}

/// Tous les éléments datés du roman, rangés dans l'ordre de l'histoire.
pub fn lister_chronologie(projet: &Projet) -> Resultat<Vec<Evenement>> {
    let racine = Path::new(&projet.racine);
    let mut v = vec![];

    // Événements libres.
    for f in entrees_triees(&racine.join(DOSSIER_CHRONOLOGIE))? {
        let nom = f.file_name().unwrap().to_string_lossy().into_owned();
        if !f.is_file() || !nom.ends_with(".md") || nom.starts_with('.') {
            continue;
        }
        let chemin = relatif(racine, &f);
        let doc = analyser_document(&fs::read_to_string(&f)?, &chemin)?;
        v.push(Evenement {
            titre: crate::avec_marque_conflit(texte_meta(&doc.meta, "titre").unwrap_or_else(|| nom.trim_end_matches(".md").into()), &nom),
            date: texte_meta(&doc.meta, "date").unwrap_or_default(),
            fin: texte_meta(&doc.meta, "fin").filter(|s| !s.is_empty()),
            fiches: liste_textes(&doc.meta, "fiches"),
            detail: String::new(),
            resume: resume(&doc.corps),
            genre: "evenement".into(),
            chemin,
        });
    }

    // Scènes datées.
    for (i, chap) in projet.chapitres.iter().enumerate() {
        for sc in &chap.scenes {
            let doc = crate::lire_document(racine, &sc.chemin)?;
            let Some(date) = texte_meta(&doc.meta, "date").filter(|d| !d.trim().is_empty()) else { continue };
            v.push(Evenement {
                chemin: sc.chemin.clone(),
                genre: "scene".into(),
                titre: sc.titre.clone(),
                date,
                fin: texte_meta(&doc.meta, "fin").filter(|s| !s.is_empty()),
                fiches: liste_textes(&doc.meta, "fiches"),
                detail: format!("Chapitre {} · {}", i + 1, chap.titre),
                resume: String::new(),
            });
        }
    }

    // Champs de type date des fiches (naissance, fondation…), et époque des
    // fiches qui décrivent un personnage à un autre moment (`epoque`, `clone_de`).
    let mut metas: HashMap<String, Map<String, Value>> = HashMap::new();
    for t in &projet.types_fiches {
        for fiche in &t.fiches {
            metas.insert(fiche.chemin.clone(), crate::lire_document(racine, &fiche.chemin)?.meta);
        }
    }
    for t in &projet.types_fiches {
        let champs: Vec<(String, String)> = t
            .modele
            .get("properties")
            .and_then(|p| p.as_object())
            .map(|props| {
                props
                    .iter()
                    .filter(|(_, p)| matches!(p.get("format").and_then(|f| f.as_str()), Some("date" | "date-souple")))
                    .map(|(k, p)| (k.clone(), p.get("title").and_then(|x| x.as_str()).unwrap_or(k).to_string()))
                    .collect()
            })
            .unwrap_or_default();
        for fiche in &t.fiches {
            let Some(meta) = metas.get(&fiche.chemin) else { continue };
            // Une copie pour une autre époque garde souvent la même naissance :
            // la date n'apparaît qu'une fois, sur la fiche d'origine.
            let origine = texte_meta(meta, "clone_de").and_then(|c| metas.get(&c));
            for (cle, titre_champ) in &champs {
                let Some(date) = texte_meta(meta, cle).filter(|d| !d.trim().is_empty()) else { continue };
                if origine.and_then(|o| texte_meta(o, cle)).as_deref() == Some(date.as_str()) {
                    continue;
                }
                v.push(Evenement {
                    chemin: fiche.chemin.clone(),
                    genre: "fiche".into(),
                    titre: format!("{titre_champ} : {}", fiche.nom),
                    date: date.get(..10).filter(|_| date.len() > 10 && date.as_bytes()[10] == b'T').unwrap_or(&date).to_string(),
                    fin: None,
                    fiches: vec![fiche.chemin.clone()],
                    detail: titre_champ.clone(),
                    resume: String::new(),
                });
            }
            // L'époque n'est placée sur la frise que si elle commence par une date (1968, 2028-05…).
            if let Some(epoque) = texte_meta(meta, "epoque").map(|e| e.trim().to_string()).filter(|e| est_datable(e)) {
                v.push(Evenement {
                    chemin: fiche.chemin.clone(),
                    genre: "fiche".into(),
                    titre: format!("Époque : {}", fiche.nom),
                    date: epoque,
                    fin: None,
                    fiches: vec![fiche.chemin.clone()],
                    detail: "Époque".into(),
                    resume: String::new(),
                });
            }
        }
    }

    let rang = |g: &str| match g {
        "fiche" => 0,
        "evenement" => 1,
        _ => 2,
    };
    v.sort_by(|a, b| {
        comparer_dates(&a.date, &b.date)
            .then_with(|| rang(&a.genre).cmp(&rang(&b.genre)))
            .then_with(|| a.chemin.cmp(&b.chemin))
    });
    Ok(v)
}

/// Crée un événement dans `chronologie/` et renvoie son chemin.
pub fn creer_evenement(racine: &Path, titre: &str, date: &str) -> Resultat<String> {
    let dossier = resoudre(racine, DOSSIER_CHRONOLOGIE)?;
    fs::create_dir_all(&dossier)?;
    let base = slug(titre);
    let mut fichier = dossier.join(format!("{base}.md"));
    let mut n = 2;
    while fichier.exists() {
        fichier = dossier.join(format!("{base}-{n}.md"));
        n += 1;
    }
    let mut meta = Map::new();
    meta.insert("titre".into(), Value::String(titre.into()));
    meta.insert("date".into(), Value::String(date.into()));
    meta.insert("fiches".into(), Value::Array(vec![]));
    let chemin = relatif(racine, &fichier);
    ecrire_document(racine, &chemin, &Document { meta, corps: String::new() })?;
    Ok(chemin)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn dates_libres() {
        assert_eq!(cle_date("1892-03-14 08h30"), vec![1892, 3, 14, 8, 30]);
        assert_eq!(cle_date("14/03/1892"), vec![1892, 3, 14]);
        assert_eq!(cle_date("-52"), vec![-52]);
        assert_eq!(cle_date("Jour 3, soir"), vec![3]);
        // Dates souples.
        assert_eq!(cle_date("14 mars 1892"), vec![1892, 3, 14]);
        assert_eq!(cle_date("Printemps 1912"), vec![1912, 4]);
        assert_eq!(cle_date("Vers 1908"), vec![1908]);
        assert_eq!(cle_date("fin août 1914"), vec![1914, 8]);
        assert_eq!(cle_date("1er décembre 1870"), vec![1870, 12, 1]);
        assert_eq!(cle_date("avant la guerre"), Vec::<i64>::new());
        assert!(cle_date("un jour").is_empty());
        assert_eq!(comparer_dates("1892-03-14", "1892-3-2"), Ordering::Greater);
        assert_eq!(comparer_dates("", "1892"), Ordering::Greater);
        assert_eq!(comparer_dates("-52", "12"), Ordering::Less);
    }

    #[test]
    fn epoques_des_fiches() {
        let dir = std::env::temp_dir().join(format!("chrono-epoques-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        crate::creer_projet(&dir, "Essai").unwrap();
        let mut modele = crate::modele_personnage();
        modele["properties"]["naissance"] = serde_json::json!({"type": "string", "format": "date", "title": "Naissance"});
        crate::ecrire_atomique(&dir.join("modeles/personnages.schema.json"), modele.to_string().as_bytes()).unwrap();
        let jeune = crate::creer_fiche(&dir, "personnages", "Marianne (28 ans)").unwrap();
        let mut d = crate::lire_document(&dir, &jeune).unwrap();
        d.meta.insert("naissance".into(), "1940-01-01".into());
        d.meta.insert("epoque".into(), "1968".into());
        crate::ecrire_document(&dir, &jeune, &d).unwrap();
        let agee = crate::creer_fiche(&dir, "personnages", "Marianne (60 ans)").unwrap();
        let mut d = crate::lire_document(&dir, &agee).unwrap();
        d.meta.insert("naissance".into(), "1940-01-01".into());
        d.meta.insert("epoque".into(), "à 60 ans".into());
        d.meta.insert("clone_de".into(), jeune.clone().into());
        crate::ecrire_document(&dir, &agee, &d).unwrap();

        let p = crate::ouvrir_projet(&dir).unwrap();
        let c = lister_chronologie(&p).unwrap();
        let titres: Vec<_> = c.iter().map(|e| e.titre.as_str()).collect();
        // Naissance une seule fois ; « à 60 ans » n'est pas une date.
        assert_eq!(titres, vec!["Naissance : Marianne (28 ans)", "Époque : Marianne (28 ans)"]);
        fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn chronologie_complete() {
        let dir = std::env::temp_dir().join(format!("chrono-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        crate::creer_projet(&dir, "Essai").unwrap();
        let mut modele = crate::modele_personnage();
        modele["properties"]["naissance"] = serde_json::json!({"type": "string", "format": "date", "title": "Naissance"});
        crate::ecrire_atomique(&dir.join("modeles/personnages.schema.json"), modele.to_string().as_bytes()).unwrap();
        let alice = crate::creer_fiche(&dir, "personnages", "Alice").unwrap();
        let mut d = crate::lire_document(&dir, &alice).unwrap();
        d.meta.insert("naissance".into(), "1870-05-02T00:00:00.000".into());
        crate::ecrire_document(&dir, &alice, &d).unwrap();

        let e = creer_evenement(&dir, "La tempête", "1892-03-10").unwrap();
        let mut d = crate::lire_document(&dir, &e).unwrap();
        d.meta.insert("fiches".into(), serde_json::json!([alice]));
        d.corps = "Le port est ravagé.".into();
        crate::ecrire_document(&dir, &e, &d).unwrap();
        creer_evenement(&dir, "Plus tard", "").unwrap();

        let p = crate::ouvrir_projet(&dir).unwrap();
        let scene = p.chapitres[0].scenes[0].chemin.clone();
        let mut d = crate::lire_document(&dir, &scene).unwrap();
        d.meta.insert("date".into(), "14/03/1892".into());
        crate::ecrire_document(&dir, &scene, &d).unwrap();

        let p = crate::ouvrir_projet(&dir).unwrap();
        let c = lister_chronologie(&p).unwrap();
        let titres: Vec<_> = c.iter().map(|e| (e.genre.as_str(), e.date.as_str())).collect();
        assert_eq!(
            titres,
            vec![("fiche", "1870-05-02"), ("evenement", "1892-03-10"), ("scene", "14/03/1892"), ("evenement", "")]
        );
        assert_eq!(c[1].fiches, vec![alice]);
        assert_eq!(c[1].resume, "Le port est ravagé.");
        assert_eq!(c[0].titre, "Naissance : Alice");
        fs::remove_dir_all(&dir).unwrap();
    }
}
