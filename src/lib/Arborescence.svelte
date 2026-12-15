<script lang="ts">
  import type { Projet } from "./api";

  type Selection = { genre: "scene" | "fiche"; chemin: string } | null;
  let { projet, selection, onchoisir, onnouveauchapitre, onnouvellescene, onnouvellefiche }: {
    projet: Projet;
    selection: Selection;
    onchoisir: (s: NonNullable<Selection>) => void;
    onnouveauchapitre: () => void;
    onnouvellescene: (chapitre: string) => void;
    onnouvellefiche: (type: string) => void;
  } = $props();

  const total = $derived(projet.chapitres.flatMap((c) => c.scenes).reduce((n, s) => n + s.mots, 0));
</script>

<nav class="arbo">
  <header>
    <strong>{projet.infos.titre}</strong>
    <span class="discret">{total.toLocaleString("fr-FR")} mots</span>
  </header>

  <div class="groupe">
    <div class="titre-groupe"><span>Manuscrit</span><button class="petit" title="Nouveau chapitre" onclick={onnouveauchapitre}>+ chapitre</button></div>
    {#each projet.chapitres as chap (chap.chemin)}
      <div class="chapitre">
        <div class="ligne-chapitre">
          <span>{chap.titre}</span>
          <button class="petit" title="Nouvelle scène" onclick={() => onnouvellescene(chap.chemin)}>+</button>
        </div>
        {#each chap.scenes as sc (sc.chemin)}
          <button class="element" class:actif={selection?.chemin === sc.chemin}
            onclick={() => onchoisir({ genre: "scene", chemin: sc.chemin })}>
            <span>{sc.titre}</span><span class="discret">{sc.mots}</span>
          </button>
        {/each}
      </div>
    {/each}
  </div>

  {#each projet.types_fiches as t (t.id)}
    <div class="groupe">
      <div class="titre-groupe"><span>{t.modele.title ?? t.id}</span><button class="petit" title="Nouvelle fiche" onclick={() => onnouvellefiche(t.id)}>+</button></div>
      {#each t.fiches as f (f.chemin)}
        <button class="element" class:actif={selection?.chemin === f.chemin}
          onclick={() => onchoisir({ genre: "fiche", chemin: f.chemin })}>{f.nom}</button>
      {/each}
    </div>
  {/each}
</nav>

<style>
  .arbo { padding: 12px 8px; overflow-y: auto; height: 100%; box-sizing: border-box; }
  header { display: flex; flex-direction: column; padding: 4px 8px 12px; }
  .groupe { margin-bottom: 16px; }
  .titre-groupe { display: flex; justify-content: space-between; align-items: center; padding: 4px 8px;
    text-transform: uppercase; font-size: .72rem; letter-spacing: .06em; color: var(--texte-discret); }
  .ligne-chapitre { display: flex; justify-content: space-between; align-items: center; padding: 6px 8px 2px; font-weight: 600; font-size: .9rem; }
  .element { display: flex; justify-content: space-between; width: 100%; text-align: left; border: none;
    background: none; padding: 5px 8px 5px 18px; border-radius: 6px; font-size: .9rem; color: inherit; }
  .element:hover { background: var(--survol); }
  .element.actif { background: var(--accent-doux); }
  .discret { color: var(--texte-discret); font-size: .8rem; }
</style>
