//! Moteur de l'IA locale (llama.cpp), utilisé par `api::ia`.

use crate::api::ia::{FragmentIa, InfosModele, MessageIa};
use crate::frb_generated::StreamSink;
use llama_cpp_2::context::params::LlamaContextParams;
use llama_cpp_2::llama_backend::LlamaBackend;
use llama_cpp_2::llama_batch::LlamaBatch;
use llama_cpp_2::model::params::LlamaModelParams;
use llama_cpp_2::model::{LlamaChatMessage, LlamaModel};
use llama_cpp_2::mtmd::{MtmdBitmap, MtmdContext, MtmdContextParams, MtmdInputText};
use llama_cpp_2::sampling::LlamaSampler;
use std::ffi::CString;
use std::num::NonZeroU32;
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{channel, Sender};
use std::sync::{Mutex, OnceLock};

pub static ANNULER: AtomicBool = AtomicBool::new(false);

pub enum Tache {
    Charger {
        modele: String,
        projection: Option<String>,
        contexte: u32,
        reponse: Sender<Result<InfosModele, String>>,
    },
    Generer {
        messages: Vec<MessageIa>,
        image: Option<String>,
        max_jetons: u32,
        temperature: f32,
        sortie: StreamSink<FragmentIa>,
    },
    Decharger,
}

pub fn travailleur() -> &'static Mutex<Sender<Tache>> {
    static T: OnceLock<Mutex<Sender<Tache>>> = OnceLock::new();
    T.get_or_init(|| {
        let (tx, rx) = channel::<Tache>();
        std::thread::Builder::new()
            .name("ia-locale".into())
            .stack_size(16 * 1024 * 1024)
            .spawn(move || {
                let mut backend = match LlamaBackend::init() {
                    Ok(b) => b,
                    Err(_) => return,
                };
                backend.void_logs();
                let mut charge: Option<Charge> = None;
                for tache in rx {
                    match tache {
                        Tache::Charger { modele, projection, contexte, reponse } => {
                            charge = None; // libère l'ancien modèle avant d'en charger un autre
                            match charger(&backend, &modele, projection.as_deref(), contexte) {
                                Ok(c) => {
                                    let infos = c.infos();
                                    charge = Some(c);
                                    let _ = reponse.send(Ok(infos));
                                }
                                Err(e) => {
                                    let _ = reponse.send(Err(e));
                                }
                            }
                        }
                        Tache::Generer { messages, image, max_jetons, temperature, sortie } => {
                            let resultat = match &mut charge {
                                Some(c) => c.generer(&backend, &messages, image.as_deref(), max_jetons, temperature, &mut |f| {
                                    let _ = sortie.add(f);
                                }),
                                None => Err("aucun modèle chargé".into()),
                            };
                            let _ = sortie.add(FragmentIa { texte: String::new(), fini: true, erreur: resultat.err(), jetons_consigne: 0 });
                        }
                        Tache::Decharger => charge = None,
                    }
                }
            })
            .expect("fil de l'IA");
        Mutex::new(tx)
    })
}

pub struct Charge {
    model: LlamaModel,
    mtmd: Option<MtmdContext>,
    nom: String,
    contexte: u32,
    gabarit: Option<String>,
}

pub fn charger(backend: &LlamaBackend, modele: &str, projection: Option<&str>, contexte: u32) -> Result<Charge, String> {
    if !Path::new(modele).exists() {
        return Err(format!("fichier introuvable : {modele}"));
    }
    let params = LlamaModelParams::default();
    let model = LlamaModel::load_from_file(backend, modele, &params).map_err(|e| format!("modèle illisible : {e}"))?;
    let mtmd = match projection.filter(|p| Path::new(p).exists()) {
        Some(p) => {
            let params = MtmdContextParams {
                use_gpu: false,
                print_timings: false,
                n_threads: fils(),
                media_marker: CString::new(llama_cpp_2::mtmd::mtmd_default_marker()).unwrap(),
                image_min_tokens: -1,
                image_max_tokens: -1,
            };
            Some(MtmdContext::init_from_file(p, &model, &params).map_err(|e| format!("projection d'images illisible : {e}"))?)
        }
        None => None,
    };
    let gabarit = model.chat_template(None).ok().and_then(|t| t.to_string().ok());
    let nom = model
        .meta_val_str("general.name")
        .unwrap_or_else(|_| Path::new(modele).file_stem().map(|s| s.to_string_lossy().into_owned()).unwrap_or_default());
    let contexte = contexte.clamp(512, model.n_ctx_train().max(512));
    Ok(Charge { model, mtmd, nom, contexte, gabarit })
}

fn fils() -> i32 {
    // Laisse un cœur à l'interface.
    std::thread::available_parallelism().map(|n| n.get().saturating_sub(1).clamp(1, 8) as i32).unwrap_or(4)
}

impl Charge {
    fn infos(&self) -> InfosModele {
        InfosModele {
            nom: self.nom.clone(),
            architecture: self.model.meta_val_str("general.architecture").unwrap_or_default(),
            contexte_entrainement: self.model.n_ctx_train(),
            contexte: self.contexte,
            vision: self.mtmd.as_ref().is_some_and(|m| m.support_vision()),
        }
    }

    /// Met la conversation en forme selon le gabarit du modèle.
    fn consigne(&self, messages: &[MessageIa]) -> Result<String, String> {
        let piece = |t| String::from_utf8_lossy(&self.model.vocab().token_to_piece(t, true, None)).into_owned();
        let vocab = self.model.vocab();
        let bos = piece(vocab.bos());
        let eos = piece(vocab.eos());
        if let Some(g) = &self.gabarit {
            if let Ok(t) = gabarit_jinja(g, messages, &bos, &eos) {
                return Ok(t);
            }
            // Gabarit trop exotique pour minijinja : moteur simplifié de llama.cpp.
            let chat: Vec<LlamaChatMessage> = messages
                .iter()
                .filter_map(|m| LlamaChatMessage::new(m.role.clone(), m.contenu.clone()).ok())
                .collect();
            if let Ok(tmpl) = llama_cpp_2::model::LlamaChatTemplate::new(g) {
                if let Ok(t) = self.model.apply_chat_template(&tmpl, &chat, true) {
                    return Ok(t);
                }
            }
        }
        // Dernier recours : format ChatML, compris par beaucoup de modèles.
        let mut t = String::new();
        for m in messages {
            t.push_str(&format!("<|im_start|>{}\n{}<|im_end|>\n", m.role, m.contenu));
        }
        t.push_str("<|im_start|>assistant\n");
        Ok(t)
    }

    pub fn generer(
        &mut self,
        backend: &LlamaBackend,
        messages: &[MessageIa],
        image: Option<&str>,
        max_jetons: u32,
        temperature: f32,
        sortie: &mut dyn FnMut(FragmentIa),
    ) -> Result<(), String> {
        ANNULER.store(false, Ordering::SeqCst);
        let mut messages: Vec<MessageIa> = messages.iter().map(|m| MessageIa { role: m.role.clone(), contenu: m.contenu.clone() }).collect();
        let marqueur = llama_cpp_2::mtmd::mtmd_default_marker().to_string();
        if image.is_some() {
            match messages.iter_mut().rev().find(|m| m.role == "user") {
                Some(m) if !m.contenu.contains(&marqueur) => m.contenu = format!("{marqueur}\n{}", m.contenu),
                _ => {}
            }
        }
        let texte = self.consigne(&messages)?;
        let n_ctx = NonZeroU32::new(self.contexte);
        let n_batch = 512u32.min(self.contexte);
        let params = LlamaContextParams::default()
            .with_n_ctx(n_ctx)
            .with_n_batch(n_batch)
            .with_n_threads(fils())
            .with_n_threads_batch(fils());
        let mut ctx = self.model.new_context(backend, params).map_err(|e| format!("mémoire insuffisante pour ce contexte : {e}"))?;

        // Lecture de la consigne (et de l'image).
        let mut n_past: i32;
        let jetons_consigne: u32;
        let mut batch = LlamaBatch::new(n_batch as usize, 1);
        match (image, self.mtmd.as_mut()) {
            (Some(chemin), Some(mtmd)) => {
                let bitmap = MtmdBitmap::from_file(mtmd, chemin, false).map_err(|e| format!("image illisible : {e}"))?;
                let morceaux = mtmd
                    .tokenize(MtmdInputText { text: texte, add_special: true, parse_special: true }, &[&bitmap])
                    .map_err(|e| format!("consigne illisible : {e}"))?;
                jetons_consigne = morceaux.total_tokens() as u32;
                if jetons_consigne + 16 > self.contexte {
                    return Err(trop_long(jetons_consigne, self.contexte));
                }
                n_past = morceaux.eval_chunks(mtmd, &mut ctx, 0, 0, n_batch as i32, true).map_err(|e| format!("lecture de l'image impossible : {e}"))?;
            }
            (Some(_), None) => return Err("ce modèle ne sait pas lire les images (fichier de projection « mmproj » manquant)".into()),
            (None, _) => {
                let jetons = self.model.vocab().tokenize(texte.as_bytes(), true, true);
                jetons_consigne = jetons.len() as u32;
                if jetons_consigne + 16 > self.contexte {
                    return Err(trop_long(jetons_consigne, self.contexte));
                }
                n_past = 0;
                for morceau in jetons.chunks(n_batch as usize) {
                    if ANNULER.load(Ordering::SeqCst) {
                        return Ok(());
                    }
                    batch.clear();
                    for (i, t) in morceau.iter().enumerate() {
                        let dernier = n_past as usize + i + 1 == jetons.len();
                        batch.add(*t, n_past + i as i32, &[0], dernier).map_err(|e| e.to_string())?;
                    }
                    ctx.decode(&mut batch).map_err(|e| format!("calcul impossible : {e}"))?;
                    n_past += morceau.len() as i32;
                }
            }
        }
        sortie(FragmentIa { texte: String::new(), fini: false, erreur: None, jetons_consigne });

        // Génération.
        let n_vocab = self.model.n_vocab();
        let mut echantillonneur = if temperature <= 0.0 {
            LlamaSampler::chain_simple([LlamaSampler::penalties(n_vocab, 64, 1.1, 0.0, 0.0), LlamaSampler::greedy()])
        } else {
            LlamaSampler::chain_simple([
                LlamaSampler::penalties(n_vocab, 64, 1.1, 0.0, 0.0),
                LlamaSampler::top_k(64),
                LlamaSampler::top_p(0.95, 1),
                LlamaSampler::min_p(0.05, 1),
                LlamaSampler::temp(temperature),
                LlamaSampler::dist(rand_seed()),
            ])
        };
        let mut filtre = FiltreReflexion::default();
        let mut octets: Vec<u8> = Vec::new();
        let limite = (self.contexte as i32 - n_past - 1).max(0).min(max_jetons as i32);
        for _ in 0..limite {
            if ANNULER.load(Ordering::SeqCst) {
                break;
            }
            let jeton = echantillonneur.sample(&ctx, -1);
            echantillonneur.accept(jeton);
            if self.model.vocab().is_eog(jeton) {
                break;
            }
            let piece = self.model.vocab().token_to_piece(jeton, true, None);
            // Jetons de structure (<s>, <bos>…) : invisibles, sauf les balises de réflexion à filtrer.
            if self.model.vocab().is_control(jeton) {
                let p = String::from_utf8_lossy(&piece);
                if !(p.contains("channel") || p.contains("think")) {
                    batch.clear();
                    batch.add(jeton, n_past, &[0], true).map_err(|e| e.to_string())?;
                    n_past += 1;
                    ctx.decode(&mut batch).map_err(|e| format!("calcul impossible : {e}"))?;
                    continue;
                }
            }
            octets.extend(piece);
            // N'envoie que des caractères complets (un accent peut tenir sur deux jetons).
            let valide = match std::str::from_utf8(&octets) {
                Ok(_) => octets.len(),
                // Octets invalides (et non un caractère simplement incomplet) : on les écarte.
                Err(e) if e.error_len().is_some() => {
                    let debut = e.valid_up_to();
                    octets.drain(debut..debut + e.error_len().unwrap_or(1));
                    std::str::from_utf8(&octets).map(|_| octets.len()).unwrap_or_else(|e| e.valid_up_to())
                }
                Err(e) => e.valid_up_to(),
            };
            if valide > 0 {
                let morceau = String::from_utf8_lossy(&octets[..valide]).into_owned();
                octets.drain(..valide);
                let visible = filtre.passer(&morceau);
                if !visible.is_empty() {
                    sortie(FragmentIa { texte: visible, fini: false, erreur: None, jetons_consigne: 0 });
                }
            }
            batch.clear();
            batch.add(jeton, n_past, &[0], true).map_err(|e| e.to_string())?;
            n_past += 1;
            ctx.decode(&mut batch).map_err(|e| format!("calcul impossible : {e}"))?;
        }
        let reste = filtre.terminer();
        if !reste.is_empty() {
            sortie(FragmentIa { texte: reste, fini: false, erreur: None, jetons_consigne: 0 });
        }
        Ok(())
    }
}

fn trop_long(jetons: u32, contexte: u32) -> String {
    format!(
        "texte trop long pour la mémoire de lecture choisie ({jetons} jetons pour {contexte} possibles) : \
         augmentez-la dans Réglages → Assistant IA, ou travaillez sur un passage plus court"
    )
}

fn rand_seed() -> u32 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.subsec_nanos()).unwrap_or(42)
}

/// Retire la « réflexion » que certains modèles écrivent avant leur réponse
/// (Gemma 4 : <|channel>thought … <channel|> ; Qwen, DeepSeek : <think> … </think>)
/// ainsi que les jetons de structure restants.
#[derive(Default)]
struct FiltreReflexion {
    tampon: String,
    dans_reflexion: bool,
}

const DEBUTS: [&str; 2] = ["<|channel>thought", "<think>"];
const FINS: [&str; 2] = ["<channel|>", "</think>"];
const PARASITES: [&str; 8] = ["<end_of_turn>", "<turn|>", "<|im_end|>", "<|eot_id|>", "<|channel>final", "<|channel>", "<eos>", "</s>"];

impl FiltreReflexion {
    fn passer(&mut self, morceau: &str) -> String {
        self.tampon.push_str(morceau);
        let mut sortie = String::new();
        loop {
            if self.dans_reflexion {
                match FINS.iter().filter_map(|f| self.tampon.find(f).map(|i| (i, f.len()))).min() {
                    Some((i, l)) => {
                        self.tampon.drain(..i + l);
                        self.dans_reflexion = false;
                    }
                    None => {
                        // Garde la fin au cas où une balise serait coupée en deux.
                        let garder = self.tampon.len().min(16);
                        let coupe = self.tampon.len() - garder;
                        let coupe = (0..=coupe).rev().find(|&i| self.tampon.is_char_boundary(i)).unwrap_or(0);
                        self.tampon.drain(..coupe);
                        return sortie;
                    }
                }
            } else {
                match DEBUTS.iter().filter_map(|d| self.tampon.find(d).map(|i| (i, d.len()))).min() {
                    Some((i, l)) => {
                        sortie.push_str(&self.tampon[..i]);
                        self.tampon.drain(..i + l);
                        self.dans_reflexion = true;
                    }
                    None => {
                        // Une balise peut commencer à la fin du tampon : on la garde pour plus tard.
                        let coupe = self.tampon.rfind('<').filter(|&i| self.tampon.len() - i < 20).unwrap_or(self.tampon.len());
                        sortie.push_str(&self.tampon[..coupe]);
                        self.tampon.drain(..coupe);
                        return nettoyer(sortie);
                    }
                }
            }
        }
    }

    fn terminer(&mut self) -> String {
        if self.dans_reflexion {
            return String::new();
        }
        nettoyer(std::mem::take(&mut self.tampon))
    }
}

fn nettoyer(mut s: String) -> String {
    for p in PARASITES {
        s = s.replace(p, "");
    }
    s
}

/// Applique un gabarit de conversation Jinja (celui fourni dans le fichier GGUF).
fn gabarit_jinja(gabarit: &str, messages: &[MessageIa], bos: &str, eos: &str) -> Result<String, String> {
    let mut env = minijinja::Environment::new();
    minijinja_contrib::add_to_environment(&mut env);
    env.set_unknown_method_callback(minijinja_contrib::pycompat::unknown_method_callback);
    env.add_function("raise_exception", |m: String| -> Result<String, minijinja::Error> {
        Err(minijinja::Error::new(minijinja::ErrorKind::InvalidOperation, m))
    });
    env.add_function("strftime_now", |_f: String| -> String { String::new() });
    env.add_template("chat", gabarit).map_err(|e| e.to_string())?;
    let msgs: Vec<_> = messages.iter().map(|m| minijinja::context! { role => m.role.clone(), content => m.contenu.clone() }).collect();
    env.get_template("chat")
        .and_then(|t| {
            t.render(minijinja::context! {
                messages => msgs,
                add_generation_prompt => true,
                bos_token => bos,
                eos_token => eos,
                enable_thinking => false,
            })
        })
        .map_err(|e| e.to_string())
        // llama.cpp ajoute lui-même le jeton de début : on évite de le doubler.
        .map(|t| if !bos.is_empty() { t.strip_prefix(bos).map(String::from).unwrap_or(t) } else { t })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::api::ia::MessageIa;

    #[test]
    fn filtre_la_reflexion() {
        let mut f = FiltreReflexion::default();
        let mut s = String::new();
        for m in ["<|chan", "nel>thought\nje réfléchis", "…<chan", "nel|>Bonjour", " à vous<turn|>"] {
            s.push_str(&f.passer(m));
        }
        s.push_str(&f.terminer());
        assert_eq!(s, "Bonjour à vous");

        let mut f = FiltreReflexion::default();
        let s = f.passer("<think>x</think>Texte final") + &f.terminer();
        assert_eq!(s, "Texte final");
    }

    /// Essai avec un vrai fichier GGUF : ATELIER_GGUF_TEST=/chemin/modele.gguf cargo test -- --ignored
    #[test]
    #[ignore]
    fn genere_avec_un_modele() {
        let chemin = std::env::var("ATELIER_GGUF_TEST").expect("ATELIER_GGUF_TEST");
        let mut backend = LlamaBackend::init().unwrap();
        backend.void_logs();
        let mut c = charger(&backend, &chemin, None, 2048).unwrap();
        let infos = c.infos();
        assert!(!infos.architecture.is_empty());
        let msgs = vec![MessageIa { role: "user".into(), contenu: "Bonjour".into() }];
        let mut texte = String::new();
        let mut consigne = 0;
        c.generer(&backend, &msgs, None, 20, 0.7, &mut |f| {
            texte.push_str(&f.texte);
            consigne = consigne.max(f.jetons_consigne);
        })
        .unwrap();
        assert!(consigne > 0);
        println!("{} ({} jetons de consigne) : {texte:?}", infos.nom, consigne);
    }

    #[test]
    fn gabarit_chatml_et_gemma() {
        let msgs = vec![
            MessageIa { role: "system".into(), contenu: "Tu es un éditeur.".into() },
            MessageIa { role: "user".into(), contenu: "Corrige.".into() },
        ];
        let chatml = "{% for m in messages %}<|im_start|>{{ m.role }}\n{{ m.content }}<|im_end|>\n{% endfor %}{% if add_generation_prompt %}<|im_start|>assistant\n{% endif %}";
        let t = gabarit_jinja(chatml, &msgs, "", "").unwrap();
        assert!(t.ends_with("<|im_start|>assistant\n"));
        assert!(t.contains("Tu es un éditeur."));
        let pycompat = "{{ bos_token }}{% for m in messages %}{{ m['role'] | upper }}: {{ m['content'].strip() }}\n{% endfor %}";
        let t = gabarit_jinja(pycompat, &msgs, "<bos>", "").unwrap();
        assert!(t.starts_with("SYSTEM: Tu es"));
    }
}
