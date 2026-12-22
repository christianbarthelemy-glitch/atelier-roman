// Journal d'écriture : mots écrits et temps passé chaque jour, objectifs du roman, sprints.
//
// Fichiers du roman (donc synchronisés) :
// - `objectifs.json` : {"mots": 120000, "echeance": "2027-06-30", "seance": 1000} ;
// - `journal/<appareil>.json` : {"2026-12-18": {"mots": 850, "secondes": 3600}, …}.
//   Un fichier par appareil : deux appareils n'écrivent jamais le même fichier,
//   et les totaux additionnent les fichiers. Si deux versions d'un même journal se
//   croisent quand même, la synchronisation les fusionne jour par jour (noyau/src/synchro.rs).
//
// Les mots comptés sont la différence nette du nombre de mots des scènes
// modifiées dans l'éditeur (un passage effacé compte en moins).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'conflits.dart';
import 'synchro.dart';

const nomFichierObjectifs = 'objectifs.json';
const nomDossierJournal = 'journal';

class Objectifs {
  Objectifs({this.mots, this.echeance, this.seance});
  int? mots;
  DateTime? echeance;
  int? seance;

  factory Objectifs.lire(Map<String, dynamic> j) => Objectifs(
        mots: (j['mots'] as num?)?.toInt(),
        echeance: DateTime.tryParse('${j['echeance'] ?? ''}'),
        seance: (j['seance'] as num?)?.toInt(),
      );

  Map<String, dynamic> versJson() => {
        if (mots != null) 'mots': mots,
        if (echeance != null) 'echeance': cleJour(echeance!),
        if (seance != null) 'seance': seance,
      };
}

typedef Jour = ({int mots, int secondes});

String cleJour(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Mots à écrire chaque jour pour tenir l'échéance (échéance comprise), ou null.
int? motsParJour({required int total, required Objectifs objectifs, DateTime? aujourdhui}) {
  final cible = objectifs.mots;
  final fin = objectifs.echeance;
  if (cible == null || fin == null) return null;
  final a = aujourdhui ?? DateTime.now();
  final jours = DateTime(fin.year, fin.month, fin.day).difference(DateTime(a.year, a.month, a.day)).inDays + 1;
  final reste = cible - total;
  if (reste <= 0) return 0;
  if (jours <= 0) return null;
  return (reste / jours).ceil();
}

/// Nombre de jours d'affilée avec des mots écrits, jusqu'à aujourd'hui (ou hier,
/// si rien n'est encore écrit aujourd'hui).
int serieDeJours(Map<String, Jour> jours, {DateTime? aujourdhui}) {
  var d = aujourdhui ?? DateTime.now();
  d = DateTime(d.year, d.month, d.day);
  if ((jours[cleJour(d)]?.mots ?? 0) <= 0) d = d.subtract(const Duration(days: 1));
  var n = 0;
  while ((jours[cleJour(d)]?.mots ?? 0) > 0) {
    n++;
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return n;
}

class JournalEcriture extends ChangeNotifier {
  JournalEcriture._();
  static final JournalEcriture instance = JournalEcriture._();

  String? _racine;
  String? _appareil;

  /// Jours de cet appareil (écrits dans son fichier) et des autres (lus seulement).
  Map<String, Jour> _mien = {};
  Map<String, Jour> _autres = {};
  Objectifs objectifs = Objectifs();

  /// Dernier nombre de mots connu de chaque scène ouverte.
  final Map<String, int> _derniers = {};
  DateTime? _derniereActivite;
  bool _aEcrire = false;
  Timer? _minuterie;

  /// Mots écrits depuis l'ouverture du roman (la séance).
  int motsSeance = 0;
  DateTime? debutSeance;

  // Sprint en cours.
  DateTime? finSprint;
  Duration dureeSprint = const Duration(minutes: 25);
  int _motsAvantSprint = 0;
  Timer? _minuterieSprint;

  /// Appelé à la fin d'un sprint : mots écrits pendant le sprint.
  void Function(int mots, Duration duree)? onFinSprint;

  bool get sprintEnCours => finSprint != null;
  int get motsSprint => motsSeance - _motsAvantSprint;
  Duration get resteSprint {
    final f = finSprint;
    if (f == null) return Duration.zero;
    final r = f.difference(DateTime.now());
    return r.isNegative ? Duration.zero : r;
  }

  String? get racine => _racine;

  /// Tous les jours, tous appareils confondus.
  Map<String, Jour> get jours {
    final s = <String, Jour>{..._autres};
    _mien.forEach((k, v) {
      final a = s[k];
      s[k] = a == null ? v : (mots: a.mots + v.mots, secondes: a.secondes + v.secondes);
    });
    return s;
  }

  Jour get aujourdhui => jours[cleJour(DateTime.now())] ?? (mots: 0, secondes: 0);

  static String _chemin(String racine, String nom) => '$racine${Platform.pathSeparator}$nom';

  static Map<String, Jour> _lireJours(Object? j) => {
        if (j is Map)
          for (final e in j.entries)
            if (e.value is Map)
              '${e.key}': (mots: ((e.value as Map)['mots'] as num?)?.toInt() ?? 0, secondes: ((e.value as Map)['secondes'] as num?)?.toInt() ?? 0),
      };

  Future<void> ouvrir(String racine) async {
    if (_racine == racine) return;
    await fermer();
    _racine = racine;
    _derniers.clear();
    motsSeance = 0;
    debutSeance = DateTime.now();
    try {
      _appareil = (await Synchro.instance.appareil()).id;
    } catch (_) {
      _appareil = 'appareil';
    }
    await relire();
  }

  /// Relit les objectifs et les journaux (après une synchronisation, par exemple).
  Future<void> relire() async {
    final r = _racine;
    if (r == null) return;
    try {
      final f = File(_chemin(r, nomFichierObjectifs));
      objectifs = await f.exists() ? Objectifs.lire((jsonDecode(await f.readAsString()) as Map).cast()) : Objectifs();
    } catch (_) {
      objectifs = Objectifs();
    }
    final autres = <String, Jour>{};
    Map<String, Jour> mien = {};
    final d = Directory(_chemin(r, nomDossierJournal));
    if (await d.exists()) {
      await for (final e in d.list()) {
        if (e is! File || !e.path.endsWith('.json')) continue;
        // Copie de conflit : le même travail, déjà compté dans le journal d'origine.
        if (estCopieConflit(e.path)) continue;
        Map<String, Jour> j;
        try {
          j = _lireJours(jsonDecode(await e.readAsString()));
        } catch (_) {
          continue;
        }
        if (e.uri.pathSegments.last == '$_appareil.json') {
          mien = j;
        } else {
          j.forEach((k, v) {
            final a = autres[k];
            autres[k] = a == null ? v : (mots: a.mots + v.mots, secondes: a.secondes + v.secondes);
          });
        }
      }
    }
    // Ce qui n'est pas encore écrit dans le fichier de cet appareil est gardé.
    if (!_aEcrire) _mien = mien;
    _autres = autres;
    notifyListeners();
  }

  Future<void> enregistrerObjectifs(Objectifs o) async {
    objectifs = o;
    notifyListeners();
    final r = _racine;
    if (r == null) return;
    await _ecrire(File(_chemin(r, nomFichierObjectifs)), o.versJson());
  }

  static Future<void> _ecrire(File f, Object json) async {
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString('${const JsonEncoder.withIndent('  ').convert(json)}\n', flush: true);
    await tmp.rename(f.path);
  }

  /// L'éditeur signale le nombre de mots actuel d'une scène.
  /// `depart` : la scène vient d'être ouverte, ce nombre sert de point de départ.
  void signaler(String scene, int mots, {bool depart = false}) {
    final avant = _derniers[scene];
    _derniers[scene] = mots;
    if (avant == null || depart) return;
    final delta = mots - avant;
    if (delta == 0) return;
    _ajouter(delta, 0);
    motsSeance += delta;
    notifyListeners();
  }

  /// Une frappe (ou une dictée) : compte le temps d'écriture, par tranches de moins de 2 minutes.
  void activite() {
    final maintenant = DateTime.now();
    final d = _derniereActivite;
    _derniereActivite = maintenant;
    if (d == null) return;
    final ecart = maintenant.difference(d).inSeconds;
    if (ecart > 0 && ecart < 120) _ajouter(0, ecart);
  }

  void _ajouter(int mots, int secondes) {
    final k = cleJour(DateTime.now());
    final a = _mien[k] ?? (mots: 0, secondes: 0);
    _mien[k] = (mots: a.mots + mots, secondes: a.secondes + secondes);
    _aEcrire = true;
    _minuterie ??= Timer(const Duration(seconds: 20), () {
      _minuterie = null;
      unawaited(enregistrer());
    });
  }

  Future<void> enregistrer() async {
    final r = _racine;
    if (r == null || !_aEcrire || _appareil == null) return;
    _aEcrire = false;
    try {
      await _ecrire(File(_chemin(r, '$nomDossierJournal${Platform.pathSeparator}$_appareil.json')),
          {for (final e in (_mien.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) e.key: {'mots': e.value.mots, 'secondes': e.value.secondes}});
    } catch (_) {
      _aEcrire = true;
    }
  }

  Future<void> fermer() async {
    _minuterie?.cancel();
    _minuterie = null;
    arreterSprint(silencieux: true);
    await enregistrer();
    _racine = null;
  }

  void demarrerSprint(Duration duree) {
    _minuterieSprint?.cancel();
    dureeSprint = duree;
    finSprint = DateTime.now().add(duree);
    _motsAvantSprint = motsSeance;
    _minuterieSprint = Timer.periodic(const Duration(seconds: 1), (_) {
      if (resteSprint == Duration.zero) {
        arreterSprint();
      } else {
        notifyListeners();
      }
    });
    notifyListeners();
  }

  void arreterSprint({bool silencieux = false}) {
    if (finSprint == null) return;
    final ecoule = dureeSprint - resteSprint;
    final mots = motsSprint;
    _minuterieSprint?.cancel();
    _minuterieSprint = null;
    finSprint = null;
    notifyListeners();
    if (!silencieux) onFinSprint?.call(mots, ecoule);
  }
}

/// « 1 h 05 » ou « 25 min ».
String dureeLisible(int secondes) {
  final m = secondes ~/ 60;
  if (m < 60) return '$m min';
  return '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')}';
}
