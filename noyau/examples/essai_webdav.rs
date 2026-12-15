// Essai manuel contre un serveur WebDAV : cargo run --example essai_webdav -- <adresse> <utilisateur> <mot de passe> <dossier distant> <dossier local>
use atelier_noyau::{synchro, webdav::WebDav};
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let w = WebDav::nouveau(&a[1], &a[2], &a[3], &a[4]).unwrap();
    let r = synchro::synchroniser(std::path::Path::new(&a[5]), &w, "essai").unwrap();
    println!("{r:?}");
}
