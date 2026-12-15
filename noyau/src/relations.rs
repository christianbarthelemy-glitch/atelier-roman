//! Relations entre fiches : clé `relations` de l'en-tête d'une fiche,
//! liste de `{ fiche: <chemin>, type: "sœur de" }`. L'autre fiche les voit
//! aussi (« Relations vers cette fiche »), sans qu'on les recopie.

use crate::{lire_document, Projet, Resultat};
use serde::Serialize;
use serde_json::Value;
use std::path::Path;

#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct Relation {
    /// Fiche qui porte la relation.
    pub de: String,
    pub vers: String,
    /// Nature du lien, en texte libre : « sœur de », « habite à »…
    pub nature: String,
    pub note: String,
}

/// Toutes les relations du roman.
pub fn lister_relations(projet: &Projet) -> Resultat<Vec<Relation>> {
    let racine = Path::new(&projet.racine);
    let mut v = vec![];
    for t in &projet.types_fiches {
        for f in &t.fiches {
            let doc = lire_document(racine, &f.chemin)?;
            let Some(Value::Array(liste)) = doc.meta.get("relations") else { continue };
            for r in liste {
                let Some(vers) = r.get("fiche").and_then(|x| x.as_str()).filter(|s| !s.is_empty()) else { continue };
                let texte = |cle: &str| r.get(cle).and_then(|x| x.as_str()).unwrap_or_default().to_string();
                v.push(Relation { de: f.chemin.clone(), vers: vers.into(), nature: texte("type"), note: texte("note") });
            }
        }
    }
    Ok(v)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn relations_dans_les_deux_sens() {
        let dir = std::env::temp_dir().join(format!("relations-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        crate::creer_projet(&dir, "Essai").unwrap();
        crate::initialiser_modeles(&dir.join("modeles")).unwrap();
        let alice = crate::creer_fiche(&dir, "personnages", "Alice").unwrap();
        let jean = crate::creer_fiche(&dir, "personnages", "Jean").unwrap();
        let mut d = lire_document(&dir, &alice).unwrap();
        d.meta.insert("relations".into(), serde_json::json!([{ "fiche": jean, "type": "sœur de" }, { "type": "vide" }]));
        crate::ecrire_document(&dir, &alice, &d).unwrap();
        let p = crate::ouvrir_projet(&dir).unwrap();
        let r = lister_relations(&p).unwrap();
        assert_eq!(r, vec![Relation { de: alice, vers: jean, nature: "sœur de".into(), note: String::new() }]);
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
