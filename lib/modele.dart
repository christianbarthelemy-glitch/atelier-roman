// Modèles de fiches (schéma JSON simplifié, fichiers <id>.schema.json).
//
// Exemple :
//   {
//     "title": "Personnages", "titleSingular": "Personnage",
//     "properties": {
//       "nom":  { "type": "string", "title": "Nom", "description": "Nom complet" },
//       "role": { "type": "string", "title": "Rôle", "enum": ["Protagoniste", "Secondaire"] }
//     },
//     "x-ordre": ["nom", "role"]
//   }
import 'dart:convert';

/// Les sortes de champs qu'on peut mettre dans une fiche.
enum SorteChamp {
  texte('Texte court'),
  texteLong('Texte long'),
  nombre('Nombre'),
  date('Date'),
  case_('Case à cocher'),
  choix('Liste de choix'),
  image('Image'),
  fiche('Lien vers une autre fiche');

  const SorteChamp(this.libelle);
  final String libelle;
}

class Champ {
  Champ({
    required this.cle,
    required this.titre,
    this.description = '',
    this.sorte = SorteChamp.texte,
    List<String>? choix,
    this.typeFicheLiee,
    this.nouveau = false,
  }) : choix = choix ?? [];

  factory Champ.depuisJson(String cle, Map<String, dynamic> json) {
    final type = (json['type'] as String?) ?? 'string';
    final format = json['format'] as String?;
    final choix = (json['enum'] as List?)?.map((e) => '$e').toList();
    final sorte = switch ((type, format)) {
      ('number' || 'integer', _) => SorteChamp.nombre,
      ('boolean', _) => SorteChamp.case_,
      (_, 'textarea') => SorteChamp.texteLong,
      (_, 'date') => SorteChamp.date,
      (_, 'image') => SorteChamp.image,
      (_, 'fiche') => SorteChamp.fiche,
      _ when choix != null => SorteChamp.choix,
      _ => SorteChamp.texte,
    };
    return Champ(
      cle: cle,
      titre: (json['title'] as String?) ?? cle,
      description: (json['description'] as String?) ?? '',
      sorte: sorte,
      choix: choix,
      typeFicheLiee: json['x-type-fiche'] as String?,
    );
  }

  /// Nom technique, utilisé dans l'en-tête des fichiers de fiche. Ne change pas
  /// quand on renomme le champ, pour ne pas perdre les valeurs déjà saisies.
  String cle;

  /// Champ ajouté dans l'éditeur et pas encore enregistré : sa clé sera tirée de son nom.
  bool nouveau;
  String titre;

  /// Explication affichée sous le champ.
  String description;
  SorteChamp sorte;
  List<String> choix;
  String? typeFicheLiee;

  bool get estImage => sorte == SorteChamp.image;
  bool get estTexteLong => sorte == SorteChamp.texteLong;
  bool get estLienFiche => sorte == SorteChamp.fiche;
  bool get estNombre => sorte == SorteChamp.nombre;
  bool get estDate => sorte == SorteChamp.date;
  bool get estCase => sorte == SorteChamp.case_;
  bool get estChoix => sorte == SorteChamp.choix;

  Map<String, dynamic> versJson() => {
        'type': switch (sorte) {
          SorteChamp.nombre => 'number',
          SorteChamp.case_ => 'boolean',
          _ => 'string',
        },
        'title': titre,
        if (description.isNotEmpty) 'description': description,
        if (sorte == SorteChamp.texteLong) 'format': 'textarea',
        if (sorte == SorteChamp.date) 'format': 'date',
        if (sorte == SorteChamp.image) 'format': 'image',
        if (sorte == SorteChamp.fiche) 'format': 'fiche',
        if (sorte == SorteChamp.fiche && typeFicheLiee != null) 'x-type-fiche': typeFicheLiee,
        if (sorte == SorteChamp.choix) 'enum': choix,
      };

  Champ copie() => Champ(
        cle: cle,
        titre: titre,
        description: description,
        sorte: sorte,
        choix: [...choix],
        typeFicheLiee: typeFicheLiee,
      );
}

class Modele {
  Modele({required this.titre, required this.titreSingulier, this.description = '', List<Champ>? champs})
      : champs = champs ?? [];

  factory Modele.depuisCarte(Map<String, dynamic> json) => Modele(
        titre: (json['title'] as String?) ?? '',
        titreSingulier: (json['titleSingular'] as String?) ?? (json['title'] as String?) ?? '',
        description: (json['description'] as String?) ?? '',
        champs: _champs(json),
      );

  factory Modele.depuisJson(String json) => Modele.depuisCarte(jsonDecode(json) as Map<String, dynamic>);

  /// Nom au pluriel (« Personnages »), affiché dans la liste de gauche.
  String titre;

  /// Nom au singulier (« Personnage »).
  String titreSingulier;
  String description;
  final List<Champ> champs;

  static List<Champ> _champs(Map<String, dynamic> json) {
    final proprietes = (json['properties'] as Map?)?.cast<String, dynamic>() ?? {};
    final ordre = (json['x-ordre'] as List?)?.cast<String>() ?? const [];
    final cles = [
      ...ordre.where(proprietes.containsKey),
      ...proprietes.keys.where((k) => !ordre.contains(k)),
    ];
    return [for (final k in cles) Champ.depuisJson(k, (proprietes[k] as Map).cast<String, dynamic>())];
  }

  Map<String, dynamic> versJson() => {
        'title': titre,
        'titleSingular': titreSingulier,
        if (description.isNotEmpty) 'description': description,
        'type': 'object',
        'properties': {for (final c in champs) c.cle: c.versJson()},
        'x-ordre': [for (final c in champs) c.cle],
      };

  Modele copie() => Modele(
        titre: titre,
        titreSingulier: titreSingulier,
        description: description,
        champs: [for (final c in champs) c.copie()],
      );

  /// Clé libre (aucun autre champ que [sauf] ne l'utilise) à partir de [base].
  String nouvelleCle(String base, {Champ? sauf}) {
    if (base.isEmpty) base = 'champ';
    var cle = base;
    var n = 2;
    while (champs.any((c) => c != sauf && c.cle == cle)) {
      cle = '$base-$n';
      n++;
    }
    return cle;
  }
}
