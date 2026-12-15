<script lang="ts">
  import { onDestroy, onMount } from "svelte";
  import { Editor } from "@tiptap/core";
  import StarterKit from "@tiptap/starter-kit";
  import { Markdown } from "@tiptap/markdown";
  import { open } from "@tauri-apps/plugin-dialog";
  import { ImageFiche } from "./image-fiche";
  import { api, urlImage, champsOrdonnes, type Projet, type Document } from "./api";

  let { projet, chemin, onouvrirfiche, onmodifie }: {
    projet: Projet;
    chemin: string;
    onouvrirfiche: (chemin: string) => void;
    onmodifie: () => void;
  } = $props();

  let element: HTMLDivElement;
  let editeur: Editor | null = $state(null);
  let doc: Document | null = $state(null);
  let titre = $state("");
  let etat = $state<"enregistre" | "modifie" | "erreur">("enregistre");
  let erreur = $state("");
  let mots = $state(0);
  let choixOuvert = $state(false);
  let minuterie: ReturnType<typeof setTimeout> | undefined;
  let version = $state(0); // force la mise à jour des boutons de mise en forme

  const fiches = $derived(projet.types_fiches.flatMap((t) => t.fiches.map((f) => ({ ...f, type: t }))));
  const nomFiche = (c: string) => fiches.find((f) => f.chemin === c)?.nom ?? c;

  function compter(texte: string) {
    return texte.split(/\s+/).filter((m) => /[\p{L}\p{N}]/u.test(m) && !m.startsWith("![")).length;
  }

  onMount(async () => {
    try {
      doc = await api.lireDocument(projet.racine, chemin);
    } catch (e) { erreur = String(e); etat = "erreur"; return; }
    titre = String(doc.meta.titre ?? "");
    editeur = new Editor({
      element,
      extensions: [
        StarterKit.configure({ link: false }),
        Markdown,
        ImageFiche.configure({
          chargerImage: (src) => urlImage(projet.racine, src),
          ouvrirFiche: (c) => onouvrirfiche(c),
          nomFiche,
        }),
      ],
      content: doc.corps,
      contentType: "markdown",
      autofocus: "end",
      onUpdate: () => { version++; planifier(); },
      onSelectionUpdate: () => version++,
    });
    mots = compter(doc.corps);
  });

  function planifier() {
    etat = "modifie";
    clearTimeout(minuterie);
    minuterie = setTimeout(enregistrer, 800);
  }

  async function enregistrer() {
    clearTimeout(minuterie);
    if (!doc || !editeur || etat !== "modifie") return;
    const corps = editeur.getMarkdown();
    const meta = { ...doc.meta, titre };
    try {
      await api.ecrireDocument(projet.racine, chemin, { meta, corps });
      doc = { meta, corps };
      mots = compter(corps);
      etat = "enregistre";
      onmodifie();
    } catch (e) { erreur = String(e); etat = "erreur"; }
  }

  onDestroy(() => {
    // Enregistre ce qui reste avant de quitter la scène.
    if (etat === "modifie") void enregistrer().finally(() => editeur?.destroy());
    else editeur?.destroy();
  });

  /** Insère l'image d'une fiche ; si la fiche n'a pas d'image, en importe une et la lui associe. */
  async function insererDepuisFiche(fc: (typeof fiches)[number]) {
    choixOuvert = false;
    if (!editeur) return;
    const ficheDoc = await api.lireDocument(projet.racine, fc.chemin);
    const champsImage = champsOrdonnes(fc.type.modele).filter(([, c]) => c.format === "image").map(([k]) => k);
    let src = champsImage.map((k) => ficheDoc.meta[k]).find((v) => typeof v === "string" && v) as string | undefined;
    if (!src) {
      const fichier = await open({ title: `Image pour ${fc.nom}`, filters: [{ name: "Images", extensions: ["png", "jpg", "jpeg", "gif", "webp", "svg"] }] });
      if (typeof fichier !== "string") return;
      src = await api.importerMedia(projet.racine, fichier);
      if (champsImage.length) {
        await api.ecrireDocument(projet.racine, fc.chemin, { ...ficheDoc, meta: { ...ficheDoc.meta, [champsImage[0]]: src } });
      }
    }
    editeur.chain().focus().insererImageFiche({ src, alt: fc.nom, fiche: fc.chemin }).run();
  }

  function actif(nom: string, attrs?: Record<string, unknown>) {
    void version; // relu à chaque frappe ou déplacement du curseur
    return editeur?.isActive(nom, attrs) ?? false;
  }
</script>

<div class="editeur">
  <div class="barre">
    <button class:actif={actif("bold")} onclick={() => editeur?.chain().focus().toggleBold().run()} title="Gras"><b>G</b></button>
    <button class:actif={actif("italic")} onclick={() => editeur?.chain().focus().toggleItalic().run()} title="Italique"><i>I</i></button>
    <button class:actif={actif("heading", { level: 2 })} onclick={() => editeur?.chain().focus().toggleHeading({ level: 2 }).run()} title="Intertitre">T</button>
    <button class:actif={actif("blockquote")} onclick={() => editeur?.chain().focus().toggleBlockquote().run()} title="Citation">«»</button>
    <button onclick={() => editeur?.chain().focus().setHorizontalRule().run()} title="Séparateur de scène">⁂</button>
    <span class="sep"></span>
    <div class="choix">
      <button onclick={() => (choixOuvert = !choixOuvert)} disabled={!fiches.length}
        title={fiches.length ? "Insérer l'image d'une fiche" : "Créez d'abord une fiche"}>Image de fiche ▾</button>
      {#if choixOuvert}
        <div class="menu">
          {#each projet.types_fiches as t (t.id)}
            {#if t.fiches.length}
              <div class="menu-titre">{t.modele.title ?? t.id}</div>
              {#each fiches.filter((f) => f.type.id === t.id) as f (f.chemin)}
                <button onclick={() => insererDepuisFiche(f)}>{f.nom}</button>
              {/each}
            {/if}
          {/each}
        </div>
      {/if}
    </div>
    <span class="etat {etat}">{etat === "enregistre" ? "Enregistré" : etat === "modifie" ? "Modifié…" : "Erreur"} · {mots.toLocaleString("fr-FR")} mots</span>
  </div>

  {#if erreur}<p class="erreur">{erreur}</p>{/if}

  <div class="page">
    <div class="colonne">
      <input class="titre-scene" bind:value={titre} oninput={planifier} placeholder="Titre de la scène" />
      <div class="texte" bind:this={element}></div>
    </div>
  </div>
</div>

<style>
  .editeur { display: flex; flex-direction: column; height: 100%; }
  .barre { display: flex; gap: 4px; align-items: center; padding: 8px 16px; border-bottom: 1px solid var(--bordure); position: relative; }
  .barre > button, .choix > button { min-width: 32px; padding: 4px 8px; }
  .barre button.actif { background: var(--accent-doux); }
  .sep { width: 1px; height: 20px; background: var(--bordure); margin: 0 6px; }
  .etat { margin-left: auto; font-size: .8rem; color: var(--texte-discret); }
  .etat.erreur { color: var(--erreur); }
  .choix { position: relative; }
  .menu { position: absolute; top: 110%; left: 0; z-index: 10; background: var(--fond); border: 1px solid var(--bordure);
    border-radius: 8px; padding: 6px; min-width: 200px; max-height: 320px; overflow-y: auto; box-shadow: 0 6px 24px rgb(0 0 0 / .12); }
  .menu button { display: block; width: 100%; text-align: left; border: none; background: none; padding: 6px 8px; }
  .menu button:hover { background: var(--survol); }
  .menu-titre { font-size: .72rem; text-transform: uppercase; color: var(--texte-discret); padding: 6px 8px 2px; }
  .page { flex: 1; overflow-y: auto; padding: 40px 24px 30vh; }
  .colonne { max-width: 48rem; margin: 0 auto; }
  .titre-scene { display: block; width: 100%; margin: 0 0 16px; border: none; background: none;
    font-family: var(--police-texte); font-size: 1.8rem; font-weight: 600; color: inherit; padding: 0; }
  .titre-scene:focus { outline: none; }
  .texte { font-family: var(--police-texte); font-size: 1.15rem; line-height: 1.7; }
  .texte :global(.tiptap) { outline: none; min-height: 50vh; }
  .texte :global(.tiptap p) { margin: 0 0 .9em; }
  .texte :global(.tiptap hr) { border: none; text-align: center; margin: 1.6em 0; }
  .texte :global(.tiptap hr::after) { content: "⁂"; color: var(--texte-discret); }
  .texte :global(.tiptap blockquote) { border-left: 3px solid var(--bordure); margin-left: 0; padding-left: 1em; color: var(--texte-discret); }
  .texte :global(figure.image-fiche) { margin: 1.4em auto; text-align: center; }
  .texte :global(figure.image-fiche img) { max-width: 100%; max-height: 60vh; border-radius: 8px; }
  .texte :global(figure.image-fiche figcaption) { font-family: var(--police-interface); font-size: .85rem; color: var(--texte-discret);
    display: flex; gap: 10px; justify-content: center; align-items: center; margin-top: 6px; }
  .texte :global(.lien-fiche) { border: none; background: var(--accent-doux); border-radius: 12px; padding: 2px 10px; font-size: .8rem; cursor: pointer; }
  .texte :global(figure.image-fiche.introuvable) { border: 1px dashed var(--erreur); padding: 12px; border-radius: 8px; }
  .texte :global(.ProseMirror-selectednode) { outline: 2px solid var(--accent); border-radius: 8px; }
</style>
