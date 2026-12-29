// Polices installées sur cet appareil : la police du livre choisie sur un autre
// appareil (réglages d'impression synchronisés avec le roman) peut manquer ici.
// Dans ce cas, l'aperçu et le PDF utilisent PT Serif, livrée avec Graphiarium.
import 'dart:io';

import 'package:flutter/services.dart' show MethodChannel;

/// Police de secours, déclarée dans pubspec.yaml (fichiers de assets/polices).
const policeDeSecours = 'PT Serif Graphiarium';

/// Noms génériques : toujours disponibles (le système choisit une police).
const _generiques = {'serif', 'sans-serif', 'monospace'};

class PolicesInstallees {
  PolicesInstallees._();
  static final PolicesInstallees instance = PolicesInstallees._();

  /// Noms des familles installées (en minuscules), null tant qu'on ne les connaît pas
  /// ou si le système ne permet pas de les lister.
  Set<String>? _familles;
  Future<void>? _chargement;

  Future<void> charger() => _chargement ??= _charger();

  Future<void> _charger() async {
    try {
      if (Platform.isLinux) {
        final r = await Process.run('fc-list', [':', 'family']);
        if (r.exitCode == 0) {
          _familles = {
            for (final l in '${r.stdout}'.split('\n'))
              for (final f in l.split(','))
                if (f.trim().isNotEmpty) f.trim().toLowerCase(),
          };
        }
      } else if (Platform.isWindows) {
        final noms = <String>{};
        for (final cle in [
          r'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts',
          r'HKCU\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts',
        ]) {
          final r = await Process.run('reg', ['query', cle]);
          if (r.exitCode != 0) continue;
          for (final l in '${r.stdout}'.split('\n')) {
            // « Garamond Bold (TrueType)    REG_SZ    GARABD.TTF »
            final m = RegExp(r'^\s+(.+?)\s+REG_SZ').firstMatch(l);
            if (m == null) continue;
            final nom = m.group(1)!.replaceAll(RegExp(r'\s*\(.*\)\s*$'), '').trim();
            for (final partie in nom.split('&')) {
              noms.add(partie.trim().toLowerCase());
            }
          }
        }
        if (noms.isNotEmpty) _familles = noms;
      } else if (Platform.isAndroid) {
        final noms = <String>{};
        for (final d in ['/system/fonts', '/product/fonts']) {
          final dossier = Directory(d);
          if (!await dossier.exists()) continue;
          await for (final f in dossier.list()) {
            final n = f.path.split('/').last.replaceFirst(RegExp(r'\.(ttf|otf|ttc)$', caseSensitive: false), '');
            noms.add(n.toLowerCase());
          }
        }
        if (noms.isNotEmpty) _familles = noms;
      } else if (Platform.isIOS) {
        final noms = await const MethodChannel('graphiarium/systeme').invokeListMethod<String>('polices');
        if (noms != null && noms.isNotEmpty) _familles = {for (final n in noms) n.toLowerCase()};
      }
    } catch (_) {}
  }

  /// La police est-elle installée ? null : on ne sait pas.
  bool? installee(String police) {
    final p = police.trim().toLowerCase();
    if (_generiques.contains(p)) return true;
    final f = _familles;
    if (f == null) return null;
    if (f.contains(p)) return true;
    // Windows (« Garamond Bold ») et Android (« NotoSerif-Regular ») : le nom des styles suit celui de la famille.
    final compact = p.replaceAll(' ', '');
    return f.any((n) => n.startsWith('$p ') || n.replaceAll(' ', '').startsWith('$compact-') || n.replaceAll(' ', '') == compact);
  }

  /// Police à utiliser pour afficher le livre : celle choisie, ou la police de secours.
  String pourAfficher(String police) => installee(police) == false ? policeDeSecours : police;
}
