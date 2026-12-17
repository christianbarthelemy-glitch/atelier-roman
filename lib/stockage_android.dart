// Android : dossier « Documents/Graphiarium », visible dans le gestionnaire de
// fichiers et conservé si l'application est désinstallée. Android demande pour
// cela l'autorisation « Accès à tous les fichiers » (Android 11 et plus).
import 'dart:io';

import 'package:flutter/services.dart';

const _canal = MethodChannel('graphiarium/stockage');

/// Chemin de Documents/Graphiarium, ou null hors Android (ou Android trop ancien).
Future<String?> dossierDocumentsAndroid() async {
  if (!Platform.isAndroid) return null;
  try {
    final d = await _canal.invokeMethod<String>('dossierDocuments');
    return d == null ? null : '$d/Graphiarium';
  } catch (_) {
    return null;
  }
}

/// Vrai si l'application peut écrire dans les dossiers partagés.
Future<bool> accesTousFichiers() async {
  try {
    return await _canal.invokeMethod<bool>('accesTousFichiers') ?? false;
  } catch (_) {
    return false;
  }
}

/// Ouvre l'écran d'Android où l'on accorde « Accès à tous les fichiers ».
Future<void> demanderAccesTousFichiers() async {
  try {
    await _canal.invokeMethod<void>('demanderAccesTousFichiers');
  } catch (_) {}
}
