<script lang="ts">
  import Accueil from "$lib/Accueil.svelte";
  import Arborescence from "$lib/Arborescence.svelte";
  import Editeur from "$lib/Editeur.svelte";
  import FicheForm from "$lib/FicheForm.svelte";
  import { onMount } from "svelte";
  import { api, type Projet } from "$lib/api";

  type Selection = { genre: "scene" | "fiche"; chemin: string } | null;
  let projet: Projet | null = $state(null);
  let selection: Selection = $state(null);
  let erreur = $state("");
  let panneauOuvert = $state(true);

  onMount(async () => {
    const dossier = await api.projetAuDemarrage().catch(() => null);
    if (dossier) { try { ouvert(await api.ouvrirProjet(dossier)); } catch (e) { erreur = String(e); } }
  });

  async function recharger() {
    if (!projet) return;
    try { projet = await api.ouvrirProjet(projet.racine); } catch (e) { erreur = String(e); }
  }

  function ouvert(p: Projet) {
    projet = p;
    const premiere = p.chapitres[0]?.scenes[0];
    selection = premiere ? { genre: "scene", chemin: premiere.chemin } : null;
  }

  async function action<T>(f: () => Promise<T>, apres?: (r: T) => void) {
    erreur = "";
    try { const r = await f(); await recharger(); apres?.(r); } catch (e) { erreur = String(e); }
  }

  // Petite fenêtre de saisie (window.prompt n'existe pas dans toutes les webviews).
  let demande: { question: string; valeur: string; valider: (t: string) => void } | null = $state(null);
  const demander = (question: string, valeur: string, valider: (t: string) => void) => (demande = { question, valeur, valider });
  function validerDemande(e: Event) {
    e.preventDefault();
    const d = demande; demande = null;
    if (d && d.valeur.trim()) d.valider(d.valeur.trim());
  }

  function nouveauChapitre() {
    demander("Titre du chapitre", "Nouveau chapitre", (t) => action(() => api.creerChapitre(projet!.racine, t)));
  }
  function nouvelleScene(chapitre: string) {
    demander("Titre de la scène", "Nouvelle scène", (t) =>
      action(() => api.creerScene(projet!.racine, chapitre, t), (c) => (selection = { genre: "scene", chemin: c })));
  }
  function nouvelleFiche(type: string) {
    demander("Nom", "", (t) =>
      action(() => api.creerFiche(projet!.racine, type, t), (c) => (selection = { genre: "fiche", chemin: c })));
  }
</script>

{#if !projet}
  <Accueil onouvert={ouvert} />
{:else}
  <div class="appli" class:replie={!panneauOuvert}>
    <aside>
      <Arborescence {projet} {selection} onchoisir={(s) => (selection = s)}
        onnouveauchapitre={nouveauChapitre} onnouvellescene={nouvelleScene} onnouvellefiche={nouvelleFiche} />
    </aside>
    <button class="bascule" title="Afficher ou masquer le panneau" onclick={() => (panneauOuvert = !panneauOuvert)}>☰</button>
    <main>
      {#if erreur}<p class="erreur bandeau">{erreur}</p>{/if}
      {#if selection?.genre === "scene"}
        {#key selection.chemin}
          <Editeur {projet} chemin={selection.chemin} onmodifie={recharger}
            onouvrirfiche={(c) => (selection = { genre: "fiche", chemin: c })} />
        {/key}
      {:else if selection?.genre === "fiche"}
        {#key selection.chemin}
          <FicheForm {projet} chemin={selection.chemin} onmodifie={recharger} />
        {/key}
      {:else}
        <p class="vide">Choisissez une scène ou une fiche.</p>
      {/if}
    </main>
  </div>
{/if}

{#if demande}
  <div class="voile" role="presentation" onclick={(e) => e.target === e.currentTarget && (demande = null)}>
    <form class="demande" onsubmit={validerDemande}>
      <label>{demande.question}
        <!-- svelte-ignore a11y_autofocus -->
        <input bind:value={demande.valeur} autofocus onkeydown={(e) => e.key === "Escape" && (demande = null)} />
      </label>
      <div class="boutons">
        <button type="button" onclick={() => (demande = null)}>Annuler</button>
        <button type="submit" class="principal">Créer</button>
      </div>
    </form>
  </div>
{/if}

<style>
  :global(:root) {
    --police-interface: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
    --police-texte: "Iowan Old Style", "Palatino Linotype", Palatino, Georgia, serif;
    --fond: #fbfaf7; --fond-panneau: #f2efe8; --texte: #23211d; --texte-discret: #77726a;
    --bordure: #e2ddd2; --survol: #ebe6db; --accent: #8a5a2b; --accent-doux: #ecdcc8; --erreur: #b3261e;
    color-scheme: light dark;
  }
  @media (prefers-color-scheme: dark) {
    :global(:root) {
      --fond: #1d1c1a; --fond-panneau: #252320; --texte: #e8e4dc; --texte-discret: #9d978c;
      --bordure: #3a3732; --survol: #2f2c28; --accent: #d39a5d; --accent-doux: #4a3825; --erreur: #f28b82;
    }
  }
  :global(body) { margin: 0; background: var(--fond); color: var(--texte); font-family: var(--police-interface); }
  :global(button) { font: inherit; color: inherit; background: var(--fond-panneau); border: 1px solid var(--bordure);
    border-radius: 6px; padding: 6px 12px; cursor: pointer; }
  :global(button:hover:not(:disabled)) { background: var(--survol); }
  :global(button:disabled) { opacity: .5; cursor: default; }
  :global(button.principal) { background: var(--accent); color: white; border-color: var(--accent); }
  :global(button.petit) { padding: 0 8px; font-size: .8rem; border: none; background: none; }
  :global(input), :global(select), :global(textarea) { font: inherit; color: inherit; background: var(--fond);
    border: 1px solid var(--bordure); border-radius: 6px; padding: 7px 10px; }
  :global(.erreur) { color: var(--erreur); }
  .appli { display: grid; grid-template-columns: 260px 1fr; height: 100vh; }
  .appli.replie { grid-template-columns: 0 1fr; }
  aside { background: var(--fond-panneau); border-right: 1px solid var(--bordure); overflow: hidden; }
  main { overflow: hidden; height: 100vh; }
  .bascule { position: fixed; bottom: 12px; left: 12px; z-index: 20; padding: 4px 10px; }
  .bandeau { padding: 8px 16px; margin: 0; }
  .vide { color: var(--texte-discret); text-align: center; margin-top: 30vh; }
  .voile { position: fixed; inset: 0; background: rgb(0 0 0 / .3); display: grid; place-items: center; z-index: 50; }
  .demande { background: var(--fond); border-radius: 10px; padding: 20px; min-width: 320px; display: flex; flex-direction: column; gap: 16px; }
  .demande label { display: flex; flex-direction: column; gap: 8px; }
  .boutons { display: flex; justify-content: end; gap: 8px; }
  @media (max-width: 720px) {
    .appli { grid-template-columns: 1fr; }
    aside { position: fixed; inset: 0 30% 0 0; z-index: 15; box-shadow: 0 0 40px rgb(0 0 0 / .2); }
    .appli.replie aside { display: none; }
  }
</style>
