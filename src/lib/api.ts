// Appels typés vers le cœur Rust (src-tauri/src/lib.rs → noyau/).
import { invoke } from "@tauri-apps/api/core";

export type Valeur = string | number | boolean | null | Valeur[] | { [cle: string]: Valeur };
export type Meta = Record<string, Valeur>;

export interface Scene { chemin: string; titre: string; statut: string | null; mots: number }
export interface Chapitre { chemin: string; titre: string; scenes: Scene[] }
export interface Fiche { chemin: string; nom: string }

export interface ChampModele {
  type?: "string" | "number" | "boolean";
  title?: string;
  format?: "textarea" | "image" | "fiche";
  enum?: string[];
  "x-type-fiche"?: string;
}
export interface Modele {
  title?: string;
  titleSingular?: string;
  properties: Record<string, ChampModele>;
  "x-ordre"?: string[];
}
export interface TypeFiche { id: string; modele: Modele; fiches: Fiche[] }

export interface Projet {
  racine: string;
  infos: { titre: string; langue: string; format: number };
  chapitres: Chapitre[];
  types_fiches: TypeFiche[];
}
export interface Document { meta: Meta; corps: string }

export const api = {
  creerProjet: (dossier: string, titre: string) => invoke<Projet>("creer_projet", { dossier, titre }),
  ouvrirProjet: (dossier: string) => invoke<Projet>("ouvrir_projet", { dossier }),
  lireDocument: (racine: string, chemin: string) => invoke<Document>("lire_document", { racine, chemin }),
  ecrireDocument: (racine: string, chemin: string, document: Document) =>
    invoke<void>("ecrire_document", { racine, chemin, document }),
  creerChapitre: (racine: string, titre: string) => invoke<string>("creer_chapitre", { racine, titre }),
  creerScene: (racine: string, chapitre: string, titre: string) =>
    invoke<string>("creer_scene", { racine, chapitre, titre }),
  creerFiche: (racine: string, typeFiche: string, nom: string) =>
    invoke<string>("creer_fiche", { racine, typeFiche, nom }),
  importerMedia: (racine: string, source: string) => invoke<string>("importer_media", { racine, source }),
  projetAuDemarrage: () => invoke<string | null>("projet_au_demarrage"),
  lireMedia: (racine: string, chemin: string) => invoke<string>("lire_media", { racine, chemin }),
};

/** Ordre d'affichage des champs d'un modèle de fiche. */
export function champsOrdonnes(modele: Modele): [string, ChampModele][] {
  const ordre = modele["x-ordre"] ?? [];
  const cles = [...ordre.filter((c) => c in modele.properties),
    ...Object.keys(modele.properties).filter((c) => !ordre.includes(c))];
  return cles.map((c) => [c, modele.properties[c]]);
}

const cacheImages = new Map<string, Promise<string>>();
/** Image du projet en URL data:, mise en cache. */
export function urlImage(racine: string, chemin: string): Promise<string> {
  const cle = `${racine}::${chemin}`;
  if (!cacheImages.has(cle)) {
    const p = api.lireMedia(racine, chemin);
    p.catch(() => cacheImages.delete(cle));
    cacheImages.set(cle, p);
  }
  return cacheImages.get(cle)!;
}
