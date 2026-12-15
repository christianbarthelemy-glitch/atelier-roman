// Bloc « image de fiche » : une image au milieu du texte, liée à une fiche
// (personnage, lieu…). En Markdown : ![légende](medias/x.jpg){fiche=fiches/personnages/alice.md}
import { Node, mergeAttributes } from "@tiptap/core";

export interface OptionsImageFiche {
  /** Renvoie l'URL affichable d'une image du projet. */
  chargerImage: (src: string) => Promise<string>;
  /** Appelé quand on clique sur le lien vers la fiche. */
  ouvrirFiche: (chemin: string) => void;
  /** Nom affiché de la fiche liée. */
  nomFiche: (chemin: string) => string;
}

const MOTIF = /^!\[([^\]\n]*)\]\(([^)\s]+)\)\{fiche=([^}\s]+)\}[ \t]*(?:\n|$)/;

declare module "@tiptap/core" {
  interface Commands<ReturnType> {
    imageFiche: {
      insererImageFiche: (attrs: { src: string; alt?: string; fiche: string }) => ReturnType;
    };
  }
}

export const ImageFiche = Node.create<OptionsImageFiche>({
  name: "imageFiche",
  group: "block",
  atom: true,
  draggable: true,

  addOptions() {
    return { chargerImage: async (s) => s, ouvrirFiche: () => {}, nomFiche: (c) => c };
  },

  addAttributes() {
    return {
      src: { default: "" },
      alt: { default: "" },
      fiche: { default: "" },
    };
  },

  parseHTML() {
    return [{
      tag: "figure[data-fiche]",
      getAttrs: (el) => {
        const e = el as HTMLElement;
        return { src: e.dataset.src ?? "", alt: e.dataset.alt ?? "", fiche: e.dataset.fiche ?? "" };
      },
    }];
  },

  renderHTML({ HTMLAttributes, node }) {
    return ["figure", mergeAttributes(HTMLAttributes, {
      "data-fiche": node.attrs.fiche, "data-src": node.attrs.src, "data-alt": node.attrs.alt,
    })];
  },

  markdownTokenizer: {
    name: "imageFiche",
    level: "block",
    start: (src: string) => {
      const m = src.match(/(^|\n)!\[[^\]\n]*\]\([^)\s]+\)\{fiche=/);
      return m ? m.index! + m[1].length : -1;
    },
    tokenize: (src: string) => {
      const m = MOTIF.exec(src);
      if (!m) return undefined;
      return { type: "imageFiche", raw: m[0], alt: m[1], src: m[2], fiche: m[3] };
    },
  },

  parseMarkdown: (token) => ({
    type: "imageFiche",
    attrs: { alt: token.alt ?? "", src: token.src ?? "", fiche: token.fiche ?? "" },
  }),

  renderMarkdown: (node) => {
    const a = node.attrs ?? {};
    const alt = String(a.alt ?? "").replace(/[\]\n]/g, " ");
    return `![${alt}](${a.src}){fiche=${a.fiche}}`;
  },

  addCommands() {
    return {
      insererImageFiche: (attrs) => ({ commands }) =>
        commands.insertContent({ type: this.name, attrs }),
    };
  },

  addNodeView() {
    return ({ node }) => {
      const figure = document.createElement("figure");
      figure.className = "image-fiche";
      figure.contentEditable = "false";
      const img = document.createElement("img");
      img.alt = node.attrs.alt;
      const legende = document.createElement("figcaption");
      const texte = document.createElement("span");
      texte.textContent = node.attrs.alt;
      const lien = document.createElement("button");
      lien.type = "button";
      lien.className = "lien-fiche";
      lien.textContent = `→ ${this.options.nomFiche(node.attrs.fiche)}`;
      lien.title = "Ouvrir la fiche";
      lien.addEventListener("click", (e) => {
        e.preventDefault();
        this.options.ouvrirFiche(node.attrs.fiche);
      });
      legende.append(texte, lien);
      figure.append(img, legende);
      this.options.chargerImage(node.attrs.src)
        .then((url) => { img.src = url; })
        .catch(() => { figure.classList.add("introuvable"); img.alt = `Image introuvable : ${node.attrs.src}`; });
      return { dom: figure };
    };
  },
});
