// Règles de l'éditeur ajoutées à celles de flutter_quill.
//
// flutter_quill range l'alignement parmi les « blocs », comme les listes : sur une
// ligne vide, Entrée « sort du bloc » au lieu de sauter une ligne. Pour une liste,
// c'est voulu ; pour un paragraphe justifié (ou centré…), Entrée effaçait
// l'alignement et ne sautait pas de ligne. Ici, une ligne qui n'a qu'un alignement
// garde un saut de ligne ordinaire, avec le même alignement.
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
// ignore: implementation_imports
import 'package:flutter_quill/src/rules/rule.dart' show RuleType;

class EntreeSurLigneAlignee extends Rule {
  const EntreeSurLigneAlignee();

  @override
  RuleType get type => RuleType.insert;

  @override
  void validateArgs(int? len, Object? data, Attribute? attribute) {}

  @override
  Delta? applyRule(Document document, int index, {int? len, Object? data, Attribute? attribute}) {
    if (data != '\n' || (len ?? 0) != 0) return null;
    final itr = DeltaIterator(document.toDelta());
    final avant = itr.skip(index);
    final ligne = itr.next();
    // Seulement sur une ligne vide (c'est là qu'intervient la sortie de bloc).
    if (ligne.data is! String || !(ligne.data as String).startsWith('\n')) return null;
    if (avant != null && !(avant.data is String && (avant.data as String).endsWith('\n'))) return null;
    final blocs = Style.fromJson(ligne.attributes).getBlocksExceptHeader();
    if (blocs.isEmpty || blocs.keys.any((k) => k != Attribute.align.key)) return null;
    return Delta()
      ..retain(index)
      ..insert('\n', ligne.attributes);
  }
}
