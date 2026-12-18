// Modèles d'IA locale : sélection conseillée, recherche sur Hugging Face,
// estimation de la mémoire nécessaire et compatibilité avec l'appareil.
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../src/rust/api/ia.dart';

/// ATELIER_HF_URL permet d'utiliser une copie de Hugging Face (essais).
final _hf = Platform.environment['ATELIER_HF_URL'] ?? 'https://huggingface.co';

/// Un fichier de modèle (GGUF) téléchargeable.
class FichierModele {
  const FichierModele({
    required this.depot,
    required this.fichier,
    required this.taille,
    this.projection,
    this.tailleProjection = 0,
    this.nom,
    this.description = '',
    this.parametres = 0,
    this.architecture = '',
    this.contexteMax = 0,
    this.licence = '',
  });

  /// Dépôt Hugging Face, par exemple « ggml-org/gemma-4-E4B-it-GGUF ».
  final String depot;
  final String fichier;
  final int taille;

  /// Fichier « mmproj » qui permet de lire les images (facultatif).
  final String? projection;
  final int tailleProjection;
  final String? nom;
  final String description;

  /// Nombre de paramètres (0 si inconnu).
  final int parametres;
  final String architecture;
  final int contexteMax;
  final String licence;

  String get titre => nom ?? fichier.split(RegExp(r'[/\\]')).last.replaceAll('.gguf', '');
  String get url => '$_hf/$depot/resolve/main/$fichier';
  String? get urlProjection => projection == null ? null : '$_hf/$depot/resolve/main/$projection';
  bool get vision => projection != null;

  /// Dossier local du dépôt.
  /// Modèle importé depuis un fichier de l'appareil (pas de téléchargement).
  bool get local => depot == local_;
  static const local_ = 'local';

  String dossier(String racine) => '$racine/${depot.replaceAll('/', '__')}';
  String chemin(String racine) => local ? fichier : '${dossier(racine)}/${fichier.split('/').last}';
  String? cheminProjection(String racine) =>
      projection == null ? null : local ? projection : '${dossier(racine)}/${projection!.split('/').last}';

  /// Identifiant unique (dépôt + fichier).
  String get cle => '$depot/$fichier';

  /// Paramètres estimés d'après la taille du fichier et la quantification du nom.
  double get milliardsDeParametres {
    if (parametres > 0) return parametres / 1e9;
    final n = fichier.toUpperCase();
    final octetsParParametre = n.contains('Q8') ? 1.06 : n.contains('Q6') ? 0.82 : n.contains('Q5') ? 0.69 : n.contains('Q3') ? 0.45
        : n.contains('Q2') ? 0.35 : n.contains('F16') || n.contains('BF16') ? 2.0 : n.contains('F32') ? 4.0 : 0.57;
    return taille / octetsParParametre / 1e9;
  }

  Map<String, dynamic> versJson() => {
        'depot': depot,
        'fichier': fichier,
        'taille': taille,
        'projection': ?projection,
        'tailleProjection': tailleProjection,
        'nom': ?nom,
        'parametres': parametres,
        'architecture': architecture,
        'contexteMax': contexteMax,
        'licence': licence,
      };

  static FichierModele depuisJson(Map<String, dynamic> j) => FichierModele(
        depot: j['depot'] as String,
        fichier: j['fichier'] as String,
        taille: (j['taille'] as num?)?.toInt() ?? 0,
        projection: j['projection'] as String?,
        tailleProjection: (j['tailleProjection'] as num?)?.toInt() ?? 0,
        nom: j['nom'] as String?,
        parametres: (j['parametres'] as num?)?.toInt() ?? 0,
        architecture: (j['architecture'] as String?) ?? '',
        contexteMax: (j['contexteMax'] as num?)?.toInt() ?? 0,
        licence: (j['licence'] as String?) ?? '',
      );
}

/// Morceaux d'un modèle découpé (« …-00001-of-00003.gguf ») : les chemins de tous les morceaux.
List<String> morceauxDe(String chemin) {
  final m = RegExp(r'-(\d{5})-of-(\d{5})\.gguf$').firstMatch(chemin);
  if (m == null) return [chemin];
  final n = int.parse(m.group(2)!);
  final base = chemin.substring(0, m.start);
  return [for (var i = 1; i <= n; i++) '$base-${'$i'.padLeft(5, '0')}-of-${m.group(2)}.gguf'];
}

/// Complète un modèle de l'appareil d'après son fichier : famille (lue dans l'en-tête GGUF)
/// et taille totale d'un modèle en plusieurs morceaux.
Future<FichierModele> completerDepuisFichier(FichierModele m, String racine) async {
  final chemin = m.chemin(racine);
  if (!await File(chemin).exists()) return m;
  var architecture = m.architecture;
  var taille = m.taille;
  try {
    final i = await infosGguf(chemin: chemin);
    if (i.architecture.isNotEmpty) architecture = i.architecture;
    if (i.morceaux > 1) {
      var total = 0;
      for (final c in morceauxDe(chemin)) {
        final f = File(c);
        if (await f.exists()) total += await f.length();
      }
      if (total > taille) taille = total;
    }
  } catch (_) {}
  if (architecture == m.architecture && taille == m.taille) return m;
  return FichierModele(
    depot: m.depot,
    fichier: m.fichier,
    taille: taille,
    projection: m.projection,
    tailleProjection: m.tailleProjection,
    nom: m.nom,
    parametres: m.parametres,
    architecture: architecture,
    contexteMax: m.contexteMax,
    licence: m.licence,
  );
}

/// Ce qui empêche de charger un modèle avec cette version, ou null s'il est utilisable :
/// famille inconnue, morceau manquant. [projection] : null si la projection d'images
/// (mmproj) est utilisable ou absente, sinon la raison pour laquelle elle sera ignorée.
Future<({String? erreur, String? projection})> verifierFichiers(String chemin, String? cheminProjection) async {
  String? erreur;
  String? projection;
  try {
    final i = await infosGguf(chemin: chemin);
    final familles = await architecturesPrisesEnCharge();
    if (i.architecture.isNotEmpty && !familles.contains(i.architecture)) {
      erreur = "La famille de ce modèle, « ${i.architecture} », n'est pas encore connue du moteur de cette version "
          "de Graphiarium (llama.cpp). D'autres logiciels, comme LM Studio, utilisent parfois un moteur plus récent. "
          'Choisissez un autre modèle dans Réglages → Assistant IA.';
    } else if (i.morceaux > 1) {
      final manquants = [for (final c in morceauxDe(chemin)) if (!await File(c).exists()) c.split(RegExp(r'[/\\]')).last];
      if (manquants.isNotEmpty) {
        erreur = 'Ce modèle est en ${i.morceaux} morceaux, et il en manque à côté du premier : ${manquants.join(', ')}.';
      }
    }
  } catch (e) {
    erreur = 'Ce fichier ne peut pas être lu comme un modèle GGUF ($e).';
  }
  if (erreur == null && cheminProjection != null) {
    try {
      final p = await infosGguf(chemin: cheminProjection);
      final types = await projectionsPrisesEnCharge();
      if (p.projection.isNotEmpty && !types.contains(p.projection)) {
        projection = 'type de projection « ${p.projection} » inconnu de cette version';
      }
    } catch (e) {
      projection = 'fichier de projection illisible';
    }
  }
  return (erreur: erreur, projection: projection);
}

/// Modèles conseillés : Gemma 4 de Google (licence Apache 2.0), bon en français,
/// capable de lire des images (manuscrit photographié).
const modelesConseilles = <FichierModele>[
  FichierModele(
    depot: 'ggml-org/gemma-4-E2B-it-GGUF',
    fichier: 'gemma-4-E2B-it-Q4_0.gguf',
    taille: 2841481184,
    projection: 'mmproj-gemma-4-E2B-it-Q8_0.gguf',
    tailleProjection: 557368096,
    nom: 'Gemma 4 — Léger (E2B)',
    description: 'Rapide, pour les appareils modestes (8 Go de mémoire). Reformulations correctes, analyses plus sommaires.',
    architecture: 'gemma4',
    licence: 'apache-2.0',
    parametres: 5100000000,
  ),
  FichierModele(
    depot: 'ggml-org/gemma-4-E4B-it-GGUF',
    fichier: 'gemma-4-E4B-it-Q4_0.gguf',
    taille: 4590807392,
    projection: 'mmproj-gemma-4-E4B-it-Q8_0.gguf',
    tailleProjection: 559874848,
    nom: 'Gemma 4 — Standard (E4B)',
    description: "Le meilleur compromis : bon français, lit les images. Conseillé à partir de 12 Go de mémoire.",
    architecture: 'gemma4',
    licence: 'apache-2.0',
    parametres: 8000000000,
  ),
  FichierModele(
    depot: 'ggml-org/gemma-4-12B-it-GGUF',
    fichier: 'gemma-4-12B-it-Q4_0.gguf',
    taille: 7219673216,
    projection: 'mmproj-gemma-4-12B-it-Q8_0.gguf',
    tailleProjection: 158987648,
    nom: 'Gemma 4 — Grand (12B)',
    description: 'Le plus fin pour le style et la cohérence, mais lent sans carte graphique. À partir de 16 Go de mémoire.',
    architecture: 'gemma4',
    licence: 'apache-2.0',
    parametres: 12000000000,
  ),
];

/// Tailles de « mémoire de lecture » (contexte, en jetons) proposées.
const contextesIa = <int, String>{
  4096: 'Prudent — 4 000 jetons (≈ 3 000 mots)',
  8192: 'Confortable — 8 000 jetons (≈ 6 000 mots)',
  16384: 'Large — 16 000 jetons (≈ 12 000 mots)',
  32768: 'Très large — 32 000 jetons (≈ 24 000 mots)',
};

enum Compatibilite { bonne, juste, insuffisante, inconnue, nonPriseEnCharge }

class Verdict {
  const Verdict(this.compatibilite, this.memoireNecessaire, this.explication);
  final Compatibilite compatibilite;

  /// Mémoire estimée, en octets.
  final int memoireNecessaire;
  final String explication;
}

String enGo(num octets) => '${(octets / 1e9).toStringAsFixed(1).replaceAll('.', ',')} Go';

/// Mémoire nécessaire : le modèle, la mémoire de lecture (cache des jetons) et une marge.
int memoireNecessaire(FichierModele m, int contexte) {
  final kv = contexte * m.milliardsDeParametres * 16 * 1024; // ≈ 16 Ko par jeton et par milliard de paramètres
  return (m.taille + m.tailleProjection + kv + 0.5e9).round();
}

Verdict evaluer(FichierModele m, int contexte, InfosMateriel materiel, List<String> architectures) {
  if (m.architecture.isNotEmpty && architectures.isNotEmpty && !architectures.contains(m.architecture)) {
    return Verdict(Compatibilite.nonPriseEnCharge, 0,
        'Famille « ${m.architecture} » non prise en charge par le moteur de cette version.');
  }
  final besoin = memoireNecessaire(m, contexte);
  final total = materiel.ramTotale.toInt();
  if (total <= 0) return Verdict(Compatibilite.inconnue, besoin, 'Environ ${enGo(besoin)} de mémoire nécessaires.');
  final texte = 'Environ ${enGo(besoin)} nécessaires sur ${enGo(total)} de mémoire';
  if (besoin <= total * 0.6) return Verdict(Compatibilite.bonne, besoin, '$texte : à l\'aise.');
  if (besoin <= total * 0.85) {
    return Verdict(Compatibilite.juste, besoin, '$texte : fonctionnera, mais fermez les applications gourmandes.');
  }
  return Verdict(Compatibilite.insuffisante, besoin, '$texte : trop lourd pour cet appareil.');
}

/// Dossier où sont rangés les modèles téléchargés.
Future<String> dossierModelesIa() async {
  final base = await getApplicationSupportDirectory();
  final d = Directory('${base.path}/modeles-ia');
  await d.create(recursive: true);
  return d.path;
}

// ------------------------------------------------------------- Hugging Face

/// Un dépôt trouvé sur Hugging Face.
class DepotHf {
  DepotHf(this.id, this.telechargements, this.jaime);
  final String id;
  final int telechargements;
  final int jaime;
}

Future<dynamic> _json(String url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final req = await client.getUrl(Uri.parse(url));
    req.headers.set('Accept', 'application/json');
    final rep = await req.close();
    final corps = await rep.transform(utf8.decoder).join();
    if (rep.statusCode != 200) throw HttpException('Hugging Face a répondu ${rep.statusCode}');
    return jsonDecode(corps);
  } finally {
    client.close();
  }
}

/// Cherche des dépôts de modèles au format GGUF.
Future<List<DepotHf>> chercherSurHuggingFace(String recherche) async {
  final q = Uri.encodeQueryComponent(recherche.trim());
  final liste = await _json('$_hf/api/models?search=$q&filter=gguf&sort=downloads&direction=-1&limit=40') as List;
  return [
    for (final m in liste.cast<Map<String, dynamic>>())
      DepotHf(m['id'] as String, (m['downloads'] as num?)?.toInt() ?? 0, (m['likes'] as num?)?.toInt() ?? 0),
  ];
}

/// Les fichiers GGUF d'un dépôt (un par quantification), avec la projection d'images s'il y en a une.
Future<List<FichierModele>> fichiersDuDepot(String depot) async {
  final infos = await _json('$_hf/api/models/$depot') as Map<String, dynamic>;
  final gguf = (infos['gguf'] as Map?)?.cast<String, dynamic>() ?? const {};
  final licence = ((infos['cardData'] as Map?)?['license'] ?? (infos['tags'] as List? ?? const [])
          .whereType<String>()
          .firstWhere((t) => t.startsWith('license:'), orElse: () => '')
          .replaceFirst('license:', ''))
      .toString();
  final arbre = await _json('$_hf/api/models/$depot/tree/main?recursive=true') as List;
  final fichiers = <(String, int)>[
    for (final f in arbre.cast<Map<String, dynamic>>())
      if (f['type'] == 'file' && (f['path'] as String).toLowerCase().endsWith('.gguf'))
        (f['path'] as String, ((f['lfs'] as Map?)?['size'] ?? f['size'] as num).toInt()),
  ];
  // Fichiers en plusieurs morceaux (-00001-of-00003) : non pris en charge ici.
  bool morcele(String n) => RegExp(r'-\d{5}-of-\d{5}\.gguf$').hasMatch(n);
  final projections = fichiers.where((f) => f.$1.toLowerCase().contains('mmproj')).toList()
    ..sort((a, b) => _rangProjection(a.$1).compareTo(_rangProjection(b.$1)));
  final projection = projections.firstOrNull;
  return [
    for (final f in fichiers)
      if (!f.$1.toLowerCase().contains('mmproj') && !f.$1.split('/').last.startsWith('mtp-') && !morcele(f.$1))
        FichierModele(
          depot: depot,
          fichier: f.$1,
          taille: f.$2,
          projection: projection?.$1,
          tailleProjection: projection?.$2 ?? 0,
          parametres: (gguf['total'] as num?)?.toInt() ?? 0,
          architecture: (gguf['architecture'] as String?) ?? '',
          contexteMax: (gguf['context_length'] as num?)?.toInt() ?? 0,
          licence: licence,
        ),
  ]..sort((a, b) => a.taille.compareTo(b.taille));
}

/// Préférence : projection Q8, puis F16, puis le reste.
int _rangProjection(String n) {
  final u = n.toUpperCase();
  return u.contains('Q8') ? 0 : u.contains('F16') ? 1 : 2;
}
