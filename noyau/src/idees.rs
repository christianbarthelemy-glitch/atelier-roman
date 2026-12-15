//! Boîte à idées d'un roman : notes rapides dans `idees/<nom>.md`
//! (en-tête : titre, etiquettes, cree ; corps : le texte de l'idée).

use crate::{analyser_document, ecrire_document, entrees_triees, relatif, resoudre, slug, texte_meta, Document, Resultat};
use serde::Serialize;
use serde_json::{Map, Value};
use std::fs;
use std::path::Path;

pub const DOSSIER_IDEES: &str = "idees";

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct Idee {
    pub chemin: String,
    pub titre: String,
    pub etiquettes: Vec<String>,
    /// Date de création, `AAAA-MM-JJ HH:MM:SS`.
    pub cree: String,
    pub texte: String,
}

pub(crate) fn liste_textes(meta: &Map<String, Value>, cle: &str) -> Vec<String> {
    match meta.get(cle) {
        Some(Value::Array(v)) => v.iter().filter_map(|x| x.as_str()).filter(|s| !s.is_empty()).map(String::from).collect(),
        Some(Value::String(s)) if !s.is_empty() => vec![s.clone()],
        _ => vec![],
    }
}

/// Idées du roman, les plus récentes d'abord.
pub fn lister_idees(racine: &Path) -> Resultat<Vec<Idee>> {
    let mut v = vec![];
    for f in entrees_triees(&racine.join(DOSSIER_IDEES))? {
        let nom = f.file_name().unwrap().to_string_lossy().into_owned();
        if !f.is_file() || !nom.ends_with(".md") {
            continue;
        }
        let chemin = relatif(racine, &f);
        let doc = analyser_document(&fs::read_to_string(&f)?, &chemin)?;
        v.push(Idee {
            titre: crate::avec_marque_conflit(texte_meta(&doc.meta, "titre").unwrap_or_default(), &nom),
            etiquettes: liste_textes(&doc.meta, "etiquettes"),
            cree: texte_meta(&doc.meta, "cree").unwrap_or_default(),
            texte: doc.corps.trim().to_string(),
            chemin,
        });
    }
    v.sort_by(|a, b| b.cree.cmp(&a.cree).then_with(|| a.chemin.cmp(&b.chemin)));
    Ok(v)
}

/// Note une idée ; le titre est facultatif (le début du texte sert de nom de fichier).
pub fn creer_idee(racine: &Path, titre: &str, texte: &str, etiquettes: &[String], cree: &str) -> Resultat<String> {
    let dossier = resoudre(racine, DOSSIER_IDEES)?;
    fs::create_dir_all(&dossier)?;
    let base_nom: String = if titre.trim().is_empty() { texte.split_whitespace().take(6).collect::<Vec<_>>().join(" ") } else { titre.into() };
    let base = slug(&base_nom);
    let mut fichier = dossier.join(format!("{base}.md"));
    let mut n = 2;
    while fichier.exists() {
        fichier = dossier.join(format!("{base}-{n}.md"));
        n += 1;
    }
    let mut meta = Map::new();
    meta.insert("titre".into(), Value::String(titre.trim().into()));
    meta.insert("etiquettes".into(), Value::Array(etiquettes.iter().map(|e| Value::String(e.clone())).collect()));
    meta.insert("cree".into(), Value::String(cree.into()));
    let chemin = relatif(racine, &fichier);
    let corps = if texte.trim().is_empty() { String::new() } else { format!("{}\n", texte.trim()) };
    ecrire_document(racine, &chemin, &Document { meta, corps })?;
    Ok(chemin)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn noter_et_lister() {
        let dir = std::env::temp_dir().join(format!("idees-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        crate::creer_projet(&dir, "Essai").unwrap();
        creer_idee(&dir, "", "Le phare s'éteint chaque nuit à trois heures", &["intrigue".into()], "2026-12-15 10:00").unwrap();
        let c = creer_idee(&dir, "Fin", "Alice repart seule.", &[], "2026-12-16 09:00").unwrap();
        assert_eq!(c, "idees/fin.md");
        let v = lister_idees(&dir).unwrap();
        assert_eq!(v.len(), 2);
        assert_eq!(v[0].titre, "Fin");
        assert_eq!(v[1].chemin, "idees/le-phare-seteint-chaque-nuit-a.md");
        assert_eq!(v[1].etiquettes, vec!["intrigue"]);
        assert_eq!(v[1].texte, "Le phare s'éteint chaque nuit à trois heures");
        fs::remove_dir_all(&dir).unwrap();
    }
}
