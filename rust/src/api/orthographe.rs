//! Correcteur orthographique français (dictionnaire Hunspell de Grammalecte,
//! lu par la bibliothèque `spellbook`, entièrement en Rust : rien à installer).

use std::collections::HashSet;
use std::sync::{LazyLock, RwLock};

static DICTIONNAIRE: LazyLock<spellbook::Dictionary> = LazyLock::new(|| {
    spellbook::Dictionary::new(include_str!("../../dictionnaires/fr.aff"), include_str!("../../dictionnaires/fr.dic"))
        .expect("dictionnaire français invalide")
});

/// Mots acceptés en plus du dictionnaire (dictionnaire personnel, noms des fiches…).
static MOTS_PERSO: LazyLock<RwLock<HashSet<String>>> = LazyLock::new(|| RwLock::new(HashSet::new()));

/// Un mot inconnu dans un texte. Positions en unités UTF-16, comme les chaînes Dart.
pub struct MotInconnu {
    pub debut: u32,
    pub longueur: u32,
}

/// Charge le dictionnaire (environ 30 ms) : à appeler au démarrage pour que la
/// première vérification soit immédiate.
pub fn preparer_orthographe() {
    LazyLock::force(&DICTIONNAIRE);
}

/// Remplace la liste des mots acceptés en plus du dictionnaire.
pub fn definir_mots_perso(mots: Vec<String>) {
    let mut m = MOTS_PERSO.write().unwrap();
    m.clear();
    m.extend(mots.into_iter().map(|w| w.trim().to_lowercase()).filter(|w| !w.is_empty()));
}

fn est_lettre(c: char) -> bool {
    c.is_alphabetic()
}

fn est_liant(c: char) -> bool {
    matches!(c, '\'' | '’' | '-' | '\u{2011}')
}

fn connu_entier(mot: &str) -> bool {
    if DICTIONNAIRE.check(mot) {
        return true;
    }
    let bas = mot.to_lowercase();
    if MOTS_PERSO.read().unwrap().contains(&bas) {
        return true;
    }
    // Apostrophe typographique ou droite : on essaie l'autre.
    if mot.contains('’') && DICTIONNAIRE.check(&mot.replace('’', "'")) {
        return true;
    }
    if mot.contains('\'') && DICTIONNAIRE.check(&mot.replace('\'', "’")) {
        return true;
    }
    false
}

/// Un mot est connu s'il est dans le dictionnaire (ou la liste perso), ou si chacune
/// de ses parties l'est (« dit-elle », « l'Atlantique », noms composés…).
pub fn mot_connu(mot: &str) -> bool {
    if mot.chars().count() < 2 || mot.chars().any(|c| c.is_ascii_digit()) {
        return true;
    }
    if connu_entier(mot) {
        return true;
    }
    // Élision : « l' », « qu' », « jusqu' »… suivie d'un mot connu.
    if let Some(i) = mot.find(['\'', '’']) {
        let apres = &mot[i + mot[i..].chars().next().unwrap().len_utf8()..];
        let avant = &mot[..i];
        if !apres.is_empty() && avant.chars().count() <= 7 && mot_connu(apres) {
            return true;
        }
    }
    if mot.contains(['-', '\u{2011}']) {
        let parties: Vec<&str> = mot.split(['-', '\u{2011}']).filter(|p| !p.is_empty()).collect();
        if parties.len() > 1 && parties.iter().all(|p| mot_connu(p)) {
            return true;
        }
    }
    false
}

/// Découpe un texte en mots : lettres, avec apostrophes et traits d'union intérieurs.
/// Renvoie (début, fin) en unités UTF-16 et le mot.
fn mots(texte: &str) -> Vec<(u32, u32, String)> {
    let car: Vec<char> = texte.chars().collect();
    let mut sortie = vec![];
    let mut pos16 = 0u32;
    let mut i = 0;
    while i < car.len() {
        if !est_lettre(car[i]) {
            pos16 += car[i].len_utf16() as u32;
            i += 1;
            continue;
        }
        let debut = pos16;
        let mut mot = String::new();
        while i < car.len() {
            let c = car[i];
            let continue_mot = est_lettre(c)
                || c.is_ascii_digit()
                || (est_liant(c) && i + 1 < car.len() && est_lettre(car[i + 1]) && !mot.is_empty());
            if !continue_mot {
                break;
            }
            mot.push(c);
            pos16 += c.len_utf16() as u32;
            i += 1;
        }
        sortie.push((debut, pos16, mot));
    }
    sortie
}

/// Mots inconnus d'un texte.
pub fn mots_inconnus(texte: String) -> Vec<MotInconnu> {
    mots(&texte)
        .into_iter()
        .filter(|(_, _, m)| !mot_connu(m))
        .map(|(d, f, _)| MotInconnu { debut: d, longueur: f - d })
        .collect()
}

/// Propositions de remplacement pour un mot (au plus `nombre`).
pub fn suggestions(mot: String, nombre: u32) -> Vec<String> {
    let mut s = vec![];
    DICTIONNAIRE.suggest(&mot, &mut s);
    let mut vus = HashSet::new();
    s.retain(|w| vus.insert(w.clone()));
    s.truncate(nombre as usize);
    s
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn repere_les_fautes() {
        let t = "Le mistral s'engouffrait dans la maisonn, dit-elle à Zorglubien. 2025 l’arrivée ecrivit".to_string();
        let fautes: Vec<String> = mots_inconnus(t.clone())
            .iter()
            .map(|m| String::from_utf16(&t.encode_utf16().collect::<Vec<_>>()[m.debut as usize..(m.debut + m.longueur) as usize]).unwrap())
            .collect();
        assert_eq!(fautes, ["maisonn", "Zorglubien", "ecrivit"]);
        definir_mots_perso(vec!["zorglubien".into()]);
        assert_eq!(mots_inconnus(t).len(), 2);
        assert!(suggestions("ecrivit".into(), 5).contains(&"écrivit".to_string()));
    }

    #[test]
    fn positions_utf16() {
        // « 😀 » occupe deux unités UTF-16.
        let m = mots_inconnus("😀 maisonn".into());
        assert_eq!((m[0].debut, m[0].longueur), (3, 7));
    }
}
