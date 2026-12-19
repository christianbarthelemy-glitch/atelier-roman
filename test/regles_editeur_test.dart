import 'package:atelier_roman/regles_editeur.dart';
import 'package:flutter/services.dart' show TextSelection;
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  QuillController paragrapheJustifie() {
    final c = QuillController.basic();
    c.document.setCustomRules(const [EntreeSurLigneAlignee()]);
    c.replaceText(0, 0, 'abc', const TextSelection.collapsed(offset: 3));
    c.formatText(0, 3, Attribute.justifyAlignment);
    return c;
  }

  void entree(QuillController c) {
    final i = c.selection.baseOffset;
    c.replaceText(i, 0, '\n', TextSelection.collapsed(offset: i + 1));
  }

  test('deux fois Entrée après un paragraphe justifié : une ligne sautée, toujours justifié', () {
    final c = paragrapheJustifie();
    entree(c);
    entree(c);
    expect(c.document.toPlainText(), 'abc\n\n\n');
    expect(c.getSelectionStyle().attributes['align']?.value, 'justify');
    c.replaceText(5, 0, 'd', const TextSelection.collapsed(offset: 6));
    expect(c.getSelectionStyle().attributes['align']?.value, 'justify');
  });

  test('une liste garde sa sortie par Entrée sur une ligne vide', () {
    final c = QuillController.basic();
    c.document.setCustomRules(const [EntreeSurLigneAlignee()]);
    c.replaceText(0, 0, 'a', const TextSelection.collapsed(offset: 1));
    c.formatText(0, 1, Attribute.ul);
    entree(c);
    entree(c);
    expect(c.document.toPlainText(), 'a\n\n');
    // La dernière ligne n'est plus dans la liste.
    expect(c.document.toDelta().last.attributes?['list'], isNull);
  });
}
