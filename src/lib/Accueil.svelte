<script lang="ts">
  import { open } from "@tauri-apps/plugin-dialog";
  import { join } from "@tauri-apps/api/path";
  import { api, type Projet } from "./api";

  let { onouvert }: { onouvert: (p: Projet) => void } = $props();
  let titre = $state("Mon roman");
  let erreur = $state("");

  async function nouveau() {
    erreur = "";
    const parent = await open({ directory: true, title: "Où créer le projet ?" });
    if (typeof parent !== "string") return;
    try {
      onouvert(await api.creerProjet(await join(parent, titre.trim() || "Mon roman"), titre.trim() || "Mon roman"));
    } catch (e) { erreur = String(e); }
  }

  async function ouvrir() {
    erreur = "";
    const dossier = await open({ directory: true, title: "Ouvrir un projet" });
    if (typeof dossier !== "string") return;
    try { onouvert(await api.ouvrirProjet(dossier)); } catch (e) { erreur = String(e); }
  }
</script>

<main class="accueil">
  <h1>Atelier Roman</h1>
  <p class="sous-titre">Vos romans sont de simples fichiers, dans le dossier et le cloud de votre choix.</p>
  <section>
    <h2>Nouveau projet</h2>
    <label>Titre <input bind:value={titre} /></label>
    <button class="principal" onclick={nouveau}>Créer…</button>
  </section>
  <section>
    <h2>Projet existant</h2>
    <button onclick={ouvrir}>Ouvrir un dossier…</button>
  </section>
  {#if erreur}<p class="erreur">{erreur}</p>{/if}
</main>

<style>
  .accueil { max-width: 520px; margin: 12vh auto; padding: 0 24px; }
  h1 { font-family: var(--police-texte); font-size: 2.4rem; margin-bottom: 4px; }
  .sous-titre { color: var(--texte-discret); margin-top: 0; }
  section { margin: 28px 0; display: flex; gap: 12px; align-items: end; flex-wrap: wrap; }
  section h2 { width: 100%; font-size: 1rem; margin: 0; }
  label { display: flex; flex-direction: column; gap: 4px; font-size: .85rem; color: var(--texte-discret); }
  input { min-width: 260px; }
</style>
