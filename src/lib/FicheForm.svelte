<script lang="ts">
  import { onDestroy, onMount } from "svelte";
  import { open } from "@tauri-apps/plugin-dialog";
  import { api, urlImage, champsOrdonnes, type Projet, type Document, type Meta } from "./api";

  let { projet, chemin, onmodifie }: { projet: Projet; chemin: string; onmodifie: () => void } = $props();

  const type = $derived(projet.types_fiches.find((t) => chemin.startsWith(`fiches/${t.id}/`)));
  const champs = $derived(type ? champsOrdonnes(type.modele) : []);
  let meta: Meta = $state({});
  let notes = $state("");
  let charge = $state(false);
  let etat = $state<"enregistre" | "modifie" | "erreur">("enregistre");
  let erreur = $state("");
  let minuterie: ReturnType<typeof setTimeout> | undefined;

  onMount(async () => {
    try {
      const d: Document = await api.lireDocument(projet.racine, chemin);
      meta = d.meta; notes = d.corps; charge = true;
    } catch (e) { erreur = String(e); }
  });

  function planifier() {
    etat = "modifie";
    clearTimeout(minuterie);
    minuterie = setTimeout(enregistrer, 600);
  }

  async function enregistrer() {
    clearTimeout(minuterie);
    if (etat !== "modifie") return;
    try {
      await api.ecrireDocument(projet.racine, chemin, { meta: $state.snapshot(meta) as Meta, corps: notes });
      etat = "enregistre";
      onmodifie();
    } catch (e) { erreur = String(e); etat = "erreur"; }
  }
  onDestroy(() => { if (etat === "modifie") void enregistrer(); });

  function changer(cle: string, valeur: string | number | null) {
    if (valeur === "" || valeur === null) delete meta[cle]; else meta[cle] = valeur;
    planifier();
  }

  async function choisirImage(cle: string) {
    const f = await open({ title: "Choisir une image", filters: [{ name: "Images", extensions: ["png", "jpg", "jpeg", "gif", "webp", "svg"] }] });
    if (typeof f !== "string") return;
    changer(cle, await api.importerMedia(projet.racine, f));
  }

  const texte = (cle: string) => (meta[cle] == null ? "" : String(meta[cle]));
</script>

<div class="fiche">
  <div class="entete">
    <span class="type">{type?.modele.titleSingular ?? type?.modele.title ?? "Fiche"}</span>
    <span class="etat">{etat === "enregistre" ? "Enregistré" : etat === "modifie" ? "Modifié…" : "Erreur"}</span>
  </div>
  {#if erreur}<p class="erreur">{erreur}</p>{/if}
  {#if charge && type}
    <form onsubmit={(e) => e.preventDefault()}>
      {#each champs as [cle, champ] (cle)}
        <label class="champ" class:large={champ.format === "textarea" || champ.format === "image"}>
          <span>{champ.title ?? cle}</span>
          {#if champ.format === "image"}
            <div class="image">
              {#if texte(cle)}
                {#await urlImage(projet.racine, texte(cle)) then url}<img src={url} alt={champ.title ?? cle} />{:catch}<em>Image introuvable</em>{/await}
              {/if}
              <div class="actions">
                <button type="button" onclick={() => choisirImage(cle)}>{texte(cle) ? "Changer…" : "Choisir une image…"}</button>
                {#if texte(cle)}<button type="button" onclick={() => changer(cle, null)}>Retirer</button>{/if}
              </div>
            </div>
          {:else if champ.format === "textarea"}
            <textarea rows="4" value={texte(cle)} oninput={(e) => changer(cle, e.currentTarget.value)}></textarea>
          {:else if champ.enum}
            <select value={texte(cle)} onchange={(e) => changer(cle, e.currentTarget.value)}>
              <option value="">—</option>
              {#each champ.enum as option (option)}<option>{option}</option>{/each}
            </select>
          {:else if champ.format === "fiche"}
            <select value={texte(cle)} onchange={(e) => changer(cle, e.currentTarget.value)}>
              <option value="">—</option>
              {#each projet.types_fiches.filter((t) => !champ["x-type-fiche"] || t.id === champ["x-type-fiche"]) as t (t.id)}
                {#each t.fiches as f (f.chemin)}<option value={f.chemin}>{f.nom}</option>{/each}
              {/each}
            </select>
          {:else if champ.type === "number"}
            <input type="number" value={texte(cle)} oninput={(e) => changer(cle, e.currentTarget.value === "" ? null : Number(e.currentTarget.value))} />
          {:else}
            <input value={texte(cle)} oninput={(e) => changer(cle, e.currentTarget.value)} />
          {/if}
        </label>
      {/each}
      <label class="champ large">
        <span>Notes libres</span>
        <textarea rows="10" bind:value={notes} oninput={planifier}></textarea>
      </label>
    </form>
    <p class="aide">Les champs viennent du modèle <code>modeles/{type.id}.schema.json</code> : modifiez-le pour ajouter ou retirer des champs.</p>
  {/if}
</div>

<style>
  .fiche { max-width: 720px; margin: 0 auto; padding: 32px 24px; overflow-y: auto; height: 100%; box-sizing: border-box; }
  .entete { display: flex; justify-content: space-between; margin-bottom: 16px; }
  .type { text-transform: uppercase; font-size: .75rem; letter-spacing: .06em; color: var(--texte-discret); }
  .etat { font-size: .8rem; color: var(--texte-discret); }
  form { display: grid; grid-template-columns: 1fr 1fr; gap: 16px; }
  .champ { display: flex; flex-direction: column; gap: 6px; font-size: .85rem; }
  .champ > span { color: var(--texte-discret); }
  .champ.large { grid-column: 1 / -1; }
  .image { display: flex; gap: 16px; align-items: end; }
  .image img { max-width: 220px; max-height: 260px; border-radius: 8px; object-fit: cover; }
  .actions { display: flex; gap: 8px; }
  textarea { font-family: var(--police-texte); font-size: 1rem; resize: vertical; }
  .aide { font-size: .8rem; color: var(--texte-discret); margin-top: 24px; }
  @media (max-width: 640px) { form { grid-template-columns: 1fr; } }
</style>
