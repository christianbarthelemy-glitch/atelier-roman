//! Correcteur de grammaire : Grammalecte (https://grammalecte.net, GPL v3),
//! dans sa version JavaScript, exécutée par le moteur QuickJS intégré.
//! Rien à installer, et rien ne quitte l'appareil.
//!
//! Le moteur vit dans un fil d'exécution à lui (QuickJS n'est pas partageable
//! entre fils) ; on lui envoie des paragraphes, il renvoie les fautes. Les
//! résultats sont gardés par paragraphe : seuls les paragraphes modifiés sont
//! revérifiés. Les fichiers de Grammalecte sont dans `rust/grammalecte/`
//! (voir `outils/grammalecte.sh`).

use std::collections::HashMap;
use std::io::Read;
use std::sync::mpsc::{channel, Sender};
use std::sync::{LazyLock, Mutex};

use rquickjs::{Context, Function, Object, Runtime};

/// Une faute de grammaire. Positions en unités UTF-16, comme les chaînes Dart.
#[derive(Clone)]
pub struct FauteGrammaire {
    pub debut: u32,
    pub longueur: u32,
    pub message: String,
    pub suggestions: Vec<String>,
    /// Identifiant de la règle Grammalecte.
    pub regle: String,
    /// Famille de la règle : `gn` (accords), `conj`, `typo`, `ppas`…
    pub categorie: String,
}

const SCRIPT: &[u8] = include_bytes!("../../grammalecte/grammalecte.js.gz");
const DONNEES: [(&str, &[u8]); 4] = [
    ("conj_data.json", include_bytes!("../../grammalecte/conj_data.json.gz")),
    ("phonet_data.json", include_bytes!("../../grammalecte/phonet_data.json.gz")),
    ("mfsp_data.json", include_bytes!("../../grammalecte/mfsp_data.json.gz")),
    ("fr-allvars.json", include_bytes!("../../grammalecte/fr-allvars.json.gz")),
];

fn decompresser(octets: &[u8]) -> String {
    let mut s = String::new();
    flate2::read::GzDecoder::new(octets).read_to_string(&mut s).expect("fichier Grammalecte illisible");
    s
}

enum Demande {
    Verifier(Vec<String>, Sender<Result<Vec<Vec<FauteGrammaire>>, String>>),
    Typographie(bool),
}

struct Moteur {
    _rt: Runtime,
    ctx: Context,
    memoire: HashMap<String, Vec<FauteGrammaire>>,
}

impl Moteur {
    fn charger() -> Result<Moteur, String> {
        let rt = Runtime::new().map_err(|e| e.to_string())?;
        rt.set_max_stack_size(16 * 1024 * 1024);
        let ctx = Context::full(&rt).map_err(|e| e.to_string())?;
        let script = decompresser(SCRIPT);
        ctx.with(|ctx| -> Result<(), String> {
            let g = ctx.globals();
            let err = |e: rquickjs::Error| e.to_string();
            g.set("self", g.clone()).map_err(err)?;
            let lire = Function::new(ctx.clone(), |chemin: String| -> String {
                let nom = chemin.rsplit('/').next().unwrap_or_default();
                DONNEES.iter().find(|(n, _)| *n == nom).map(|(_, o)| decompresser(o)).unwrap_or_default()
            })
            .map_err(err)?;
            g.set("__lire", lire).map_err(err)?;
            let console = Object::new(ctx.clone()).map_err(err)?;
            let rien = Function::new(ctx.clone(), |_: rquickjs::function::Rest<rquickjs::Value>| {}).map_err(err)?;
            console.set("log", rien.clone()).map_err(err)?;
            console.set("error", rien).map_err(err)?;
            g.set("console", console).map_err(err)?;
            let r: rquickjs::Result<()> = ctx.eval(
                script
                    + r#"
helpers.loadFile = (p) => __lire(p);
conj.init(helpers.loadFile("conj_data.json"));
phonet.init(helpers.loadFile("phonet_data.json"));
mfsp.init(helpers.loadFile("mfsp_data.json"));
gc_engine.load("JavaScript", "aHSL", "");
// Texte brut (pas de Markdown ni de HTML) ; typographie fine désactivée par défaut.
for (const [o, v] of [["md", false], ["html", false], ["apos", false], ["esp", false], ["nbsp", false]]) gc_engine.setOption(o, v);
function __verifier (s) { return JSON.stringify(gc_engine.parse(s.normalize("NFC"), "FR", false, null, false)); }
function __typographie (b) { for (const o of ["apos", "esp", "nbsp"]) gc_engine.setOption(o, b); }
"#,
            );
            r.map_err(|e| match e {
                rquickjs::Error::Exception => format!("{:?}", ctx.catch()),
                e => e.to_string(),
            })
        })?;
        Ok(Moteur { _rt: rt, ctx, memoire: HashMap::new() })
    }

    fn verifier(&mut self, paragraphe: &str) -> Result<Vec<FauteGrammaire>, String> {
        if paragraphe.trim().is_empty() {
            return Ok(vec![]);
        }
        if let Some(v) = self.memoire.get(paragraphe) {
            return Ok(v.clone());
        }
        let json: String = self.ctx.with(|ctx| -> rquickjs::Result<String> {
            let f: Function = ctx.globals().get("__verifier")?;
            f.call((paragraphe,))
        })
        .map_err(|e| e.to_string())?;
        let brut: Vec<serde_json::Value> = serde_json::from_str(&json).map_err(|e| e.to_string())?;
        let mut v: Vec<FauteGrammaire> = brut
            .iter()
            .filter_map(|f| {
                let debut = f.get("nStart")?.as_u64()? as u32;
                let fin = f.get("nEnd")?.as_u64()? as u32;
                let texte = |c: &str| f.get(c).and_then(|x| x.as_str()).unwrap_or_default().to_string();
                Some(FauteGrammaire {
                    debut,
                    longueur: fin.saturating_sub(debut),
                    message: texte("sMessage"),
                    suggestions: f
                        .get("aSuggestions")
                        .and_then(|s| s.as_array())
                        .map(|a| a.iter().filter_map(|x| x.as_str().map(String::from)).collect())
                        .unwrap_or_default(),
                    regle: texte("sRuleId"),
                    categorie: texte("sType"),
                })
            })
            .collect();
        v.sort_by_key(|f| f.debut);
        if self.memoire.len() > 20_000 {
            self.memoire.clear();
        }
        self.memoire.insert(paragraphe.to_string(), v.clone());
        Ok(v)
    }

    fn typographie(&mut self, oui: bool) {
        let _ = self.ctx.with(|ctx| -> rquickjs::Result<()> {
            let f: Function = ctx.globals().get("__typographie")?;
            f.call((oui,))
        });
        self.memoire.clear();
    }
}

static CANAL: LazyLock<Mutex<Sender<Demande>>> = LazyLock::new(|| {
    let (tx, rx) = channel::<Demande>();
    std::thread::Builder::new()
        .name("grammalecte".into())
        // QuickJS et les expressions régulières de Grammalecte demandent une pile confortable.
        .stack_size(32 * 1024 * 1024)
        .spawn(move || {
            let mut moteur: Option<Result<Moteur, String>> = None;
            let mut typo = false;
            for d in rx {
                let m = moteur.get_or_insert_with(|| {
                    Moteur::charger().map(|mut m| {
                        if typo {
                            m.typographie(true);
                        }
                        m
                    })
                });
                match d {
                    Demande::Typographie(b) => {
                        typo = b;
                        if let Ok(m) = m {
                            m.typographie(b);
                        }
                    }
                    Demande::Verifier(paragraphes, retour) => {
                        let r = match m {
                            Ok(m) => paragraphes.iter().map(|p| m.verifier(p)).collect(),
                            Err(e) => Err(format!("Grammalecte n'a pas pu démarrer : {e}")),
                        };
                        let _ = retour.send(r);
                    }
                }
            }
        })
        .expect("fil Grammalecte");
    Mutex::new(tx)
});

fn envoyer(d: Demande) {
    let _ = CANAL.lock().unwrap().send(d);
}

/// Charge Grammalecte en arrière-plan (environ une demi-seconde), pour que la
/// première vérification soit rapide.
pub fn preparer_grammaire() {
    envoyer(Demande::Verifier(vec![], channel().0));
}

/// Active la typographie fine : apostrophes typographiques, espaces insécables.
pub fn definir_typographie(active: bool) {
    envoyer(Demande::Typographie(active));
}

/// Fautes de grammaire d'un texte (paragraphes séparés par des retours à la ligne).
pub fn verifier_grammaire(texte: String) -> Result<Vec<FauteGrammaire>, String> {
    let mut paragraphes = vec![];
    let mut decalages = vec![];
    let mut pos = 0u32;
    for p in texte.split('\n') {
        paragraphes.push(p.to_string());
        decalages.push(pos);
        pos += p.encode_utf16().count() as u32 + 1;
    }
    let (tx, rx) = channel();
    envoyer(Demande::Verifier(paragraphes, tx));
    let resultats = rx.recv().map_err(|_| "Grammalecte s'est arrêté".to_string())??;
    Ok(resultats
        .into_iter()
        .zip(decalages)
        .flat_map(|(v, d)| v.into_iter().map(move |f| FauteGrammaire { debut: f.debut + d, ..f }))
        .collect())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn trouve_les_fautes() {
        let t = "Titre\nLes enfant mangent des pomme.\n\nIl sont partis hier, et je veut venir.";
        let v = verifier_grammaire(t.into()).unwrap();
        let mots: Vec<String> = v
            .iter()
            .map(|f| String::from_utf16(&t.encode_utf16().collect::<Vec<_>>()[f.debut as usize..(f.debut + f.longueur) as usize]).unwrap())
            .collect();
        assert!(mots.contains(&"enfant".to_string()), "{mots:?}");
        assert!(mots.contains(&"pomme".to_string()), "{mots:?}");
        assert!(mots.contains(&"veut".to_string()), "{mots:?}");
        let f = v.iter().find(|f| f.categorie == "gn").unwrap();
        assert!(!f.message.is_empty());
        assert_eq!(f.suggestions, vec!["enfants"]);
        // Apostrophe droite acceptée par défaut.
        assert!(verifier_grammaire("L'enfant mange.".into()).unwrap().is_empty());
        // Deuxième passage : servi par la mémoire.
        assert_eq!(verifier_grammaire(t.into()).unwrap().len(), v.len());
    }
}
