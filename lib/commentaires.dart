// Commentaires de révision en marge : une remarque attachée à un passage d'une scène
// (« à vérifier », « trop long »). Ils sont rangés dans l'en-tête de la scène
// (meta « commentaires »), jamais exportés, et se cochent une fois traités.
// Le passage est retrouvé par son texte (l'extrait), à la place la plus proche de
// celle où il a été commenté.

class Commentaire {
  Commentaire({required this.id, required this.extrait, required this.texte, this.position = 0, this.fait = false, DateTime? date})
      : date = date ?? DateTime.now();
  final String id;
  String extrait;
  String texte;

  /// Position du passage dans le texte au moment du commentaire (pour choisir parmi
  /// plusieurs occurrences de l'extrait).
  int position;
  bool fait;
  final DateTime date;

  Map<String, dynamic> versJson() => {
        'id': id,
        'extrait': extrait,
        'texte': texte,
        'position': position,
        if (fait) 'fait': true,
        'date': date.toIso8601String().substring(0, 16),
      };

  static Commentaire? depuisJson(Object? j) {
    if (j is! Map) return null;
    final extrait = '${j['extrait'] ?? ''}';
    if (extrait.isEmpty) return null;
    return Commentaire(
      id: '${j['id'] ?? DateTime.now().microsecondsSinceEpoch}',
      extrait: extrait,
      texte: '${j['texte'] ?? ''}',
      position: (j['position'] as num?)?.toInt() ?? 0,
      fait: j['fait'] == true,
      date: DateTime.tryParse('${j['date'] ?? ''}'),
    );
  }
}

List<Commentaire> commentairesDe(Map<String, dynamic> meta) => [
      for (final j in (meta['commentaires'] as List? ?? const [])) ?Commentaire.depuisJson(j),
    ];

void poserCommentaires(Map<String, dynamic> meta, List<Commentaire> liste) {
  if (liste.isEmpty) {
    meta.remove('commentaires');
  } else {
    meta['commentaires'] = [for (final c in liste) c.versJson()];
  }
}

/// Place du passage commenté dans [texte] : l'occurrence de l'extrait la plus proche
/// de sa position d'origine, ou null s'il a disparu.
int? placeDuCommentaire(String texte, Commentaire c) {
  if (c.extrait.isEmpty) return null;
  int? meilleure;
  var i = texte.indexOf(c.extrait);
  while (i >= 0) {
    if (meilleure == null || (i - c.position).abs() < (meilleure - c.position).abs()) meilleure = i;
    i = texte.indexOf(c.extrait, i + 1);
  }
  return meilleure;
}
