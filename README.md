# Atelier Roman

Logiciel d'écriture de romans pour Linux, Windows, macOS, iOS et Android : manuscrit découpé en chapitres et scènes, fiches entièrement configurables (personnages, lieux…), images au milieu du texte liées à une fiche, et synchronisation via le cloud de votre choix.

![Éditeur](docs/captures/editeur.png)

## Principes

- **Vos textes sont de simples fichiers.** Un roman est un dossier de fichiers Markdown, lisibles sans le logiciel et faciles à synchroniser (Dropbox, OneDrive, Google Drive, Nextcloud, Syncthing…).
- **Fiches configurables.** Chaque type de fiche est décrit par un modèle `modeles/<type>.schema.json` ; le formulaire est généré à partir de ce modèle.
- **Images liées.** Une image insérée dans le texte garde un lien vers sa fiche : `![Alice sur le quai](medias/alice.png){fiche=fiches/personnages/alice.md}`.

## Format d'un projet

```
MonRoman/
  projet.json                  titre, langue, version du format
  manuscrit/
    01-larrivee/
      _chapitre.md             titre du chapitre
      001-le-quai.md           une scène : en-tête YAML + texte Markdown
  fiches/personnages/alice.md  en-tête YAML = champs de la fiche, corps = notes
  modeles/personnages.schema.json
  medias/alice.png
  .cache/                      index local, jamais synchronisé
```

Un exemple complet se trouve dans [`exemples/Le Port des Brumes`](exemples/Le%20Port%20des%20Brumes).

## Architecture

| Dossier | Rôle |
| --- | --- |
| `noyau/` | Cœur en Rust, indépendant de Tauri : format de projet, lecture/écriture atomique, fiches, médias. Testé seul. |
| `src-tauri/` | Coquille Tauri 2 : expose le cœur à l'interface (commandes), fenêtres, dialogues. |
| `src/` | Interface en TypeScript + Svelte 5, éditeur TipTap 3 (ProseMirror). |
| `src/lib/image-fiche.ts` | Le bloc « image de fiche » de l'éditeur et sa syntaxe Markdown. |

## Développement

Prérequis : Node.js 22+, Rust stable, et les [prérequis Tauri](https://tauri.app/start/prerequisites/) de votre système.

```bash
npm install
npm run tauri dev                       # lancer l'application
npm run tauri dev -- -- "chemin/vers/MonRoman"   # ouvrir directement un projet
npm test                                # tests de l'éditeur (Markdown, images liées)
npm run test:rust                       # tests du cœur Rust
npm run check                           # vérification TypeScript/Svelte
```

Mobile : `npm run tauri android init` puis `npm run tauri android dev` ; pour iOS, `npm run tauri ios init` sur un Mac.

## État du prototype

Fait : création et ouverture de projet, chapitres et scènes, éditeur avec enregistrement automatique, fiches générées depuis leur modèle, images importées et liées aux fiches, comptage de mots.

À venir : synchronisation intégrée (Apache OpenDAL) et gestion des conflits, index SQLite (recherche, apparitions d'une fiche), éditeur de modèles de fiches, réorganisation par glisser-déposer, export DOCX/EPUB/PDF, versions mobiles.
