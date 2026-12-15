// Modèles de fiches (schéma JSON simplifié, fichiers modeles/<type>.schema.json).
import 'dart:convert';

class Champ {
  Champ(this.cle, Map<String, dynamic> json)
      : titre = (json['title'] as String?) ?? cle,
        type = (json['type'] as String?) ?? 'string',
        format = json['format'] as String?,
        choix = (json['enum'] as List?)?.cast<String>(),
        typeFicheLiee = json['x-type-fiche'] as String?;

  final String cle;
  final String titre;
  final String type;
  final String? format;
  final List<String>? choix;
  final String? typeFicheLiee;

  bool get estImage => format == 'image';
  bool get estTexteLong => format == 'textarea';
  bool get estLienFiche => format == 'fiche';
  bool get estNombre => type == 'number';
}

class Modele {
  Modele(Map<String, dynamic> json)
      : titre = (json['title'] as String?) ?? '',
        titreSingulier = (json['titleSingular'] as String?) ?? (json['title'] as String?) ?? '',
        champs = _champs(json);

  factory Modele.depuisJson(String json) => Modele(jsonDecode(json) as Map<String, dynamic>);

  final String titre;
  final String titreSingulier;
  final List<Champ> champs;

  static List<Champ> _champs(Map<String, dynamic> json) {
    final proprietes = (json['properties'] as Map?)?.cast<String, dynamic>() ?? {};
    final ordre = (json['x-ordre'] as List?)?.cast<String>() ?? const [];
    final cles = [
      ...ordre.where(proprietes.containsKey),
      ...proprietes.keys.where((k) => !ordre.contains(k)),
    ];
    return [for (final k in cles) Champ(k, (proprietes[k] as Map).cast<String, dynamic>())];
  }
}
