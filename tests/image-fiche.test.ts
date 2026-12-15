// @vitest-environment happy-dom
import { describe, expect, it } from "vitest";
import { Editor } from "@tiptap/core";
import StarterKit from "@tiptap/starter-kit";
import { Markdown } from "@tiptap/markdown";
import { ImageFiche } from "../src/lib/image-fiche";

function editeur(md: string) {
  return new Editor({
    extensions: [StarterKit.configure({ link: false }), Markdown, ImageFiche],
    content: md,
    contentType: "markdown",
  });
}

describe("bloc image de fiche", () => {
  const md = "Alice arrive au **port**.\n\n![Alice au port](medias/alice.jpg){fiche=fiches/personnages/alice.md}\n\nElle regarde la mer.";

  it("lit la syntaxe Markdown en bloc lié à une fiche", () => {
    const e = editeur(md);
    const blocs = e.getJSON().content!;
    expect(blocs.map((b) => b.type)).toEqual(["paragraph", "imageFiche", "paragraph"]);
    expect(blocs[1].attrs).toEqual({ src: "medias/alice.jpg", alt: "Alice au port", fiche: "fiches/personnages/alice.md" });
  });

  it("réécrit le même Markdown (aller-retour sans perte)", () => {
    const e = editeur(md);
    expect(e.getMarkdown().trim()).toBe(md);
    expect(editeur(e.getMarkdown()).getJSON()).toEqual(e.getJSON());
  });

  it("laisse les images ordinaires tranquilles", () => {
    const e = editeur("Texte ![simple](a.png) suite.");
    expect(JSON.stringify(e.getJSON())).not.toContain("imageFiche");
  });

  it("insère un bloc par commande", () => {
    const e = editeur("Début.");
    e.chain().focus("end").insererImageFiche({ src: "medias/port.jpg", alt: "Le port", fiche: "fiches/lieux/port.md" }).run();
    expect(e.getMarkdown()).toContain("![Le port](medias/port.jpg){fiche=fiches/lieux/port.md}");
  });
});
