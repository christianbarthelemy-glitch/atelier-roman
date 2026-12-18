// Pages « hors récit » (avertissement, remerciements…) : un chapitre marqué `hors_recit`
// n'a qu'un texte, n'est pas numéroté, et ses mots ne comptent ni dans les totaux ni dans
// les analyses. Il reste dans l'aperçu et les exports, à sa place.
import 'src/rust/api/projet.dart';

extension Recit on ProjetInfo {
  /// Chapitres de l'histoire, sans les pages hors récit.
  List<ChapitreInfo> get chapitresDuRecit => [for (final c in chapitres) if (!c.horsRecit) c];

  /// Numéro du chapitre dans l'histoire (1, 2…), 0 pour une page hors récit.
  int numeroDe(ChapitreInfo chapitre) {
    if (chapitre.horsRecit) return 0;
    var n = 0;
    for (final c in chapitres) {
      if (!c.horsRecit) n++;
      if (c.chemin == chapitre.chemin) return n;
    }
    return 0;
  }

  /// Mots de l'histoire (pages hors récit exclues).
  int get motsDuRecit => chapitresDuRecit.expand((c) => c.scenes).fold<int>(0, (n, s) => n + s.mots);

  /// La scène appartient-elle à une page hors récit ?
  bool horsRecit(String scene) => chapitres.any((c) => c.horsRecit && c.scenes.any((s) => s.chemin == scene));
}

ProjetInfo? _source;
ProjetInfo? _recit;

/// Le roman sans ses pages hors récit (pour les analyses, l'assistant et les objectifs).
/// Le même objet est rendu tant que le roman n'a pas été relu.
ProjetInfo projetDuRecit(ProjetInfo p) {
  if (!p.chapitres.any((c) => c.horsRecit)) return p;
  if (identical(p, _source)) return _recit!;
  _source = p;
  return _recit = ProjetInfo(
    racine: p.racine,
    titre: p.titre,
    niveaux: p.niveaux,
    livres: p.livres,
    chapitres: p.chapitresDuRecit,
    typesFiches: p.typesFiches,
  );
}
