// Écran « Conflits de synchronisation » : pour chaque fichier modifié des deux
// côtés, on compare les deux versions et on choisit celle à garder.
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../conflits.dart';

class EcranConflits extends StatefulWidget {
  const EcranConflits({super.key, this.dossier, this.premier});

  /// Dossier où chercher (par défaut : le dossier des romans).
  final String? dossier;

  /// Copie à montrer en premier (chemin complet), par exemple la scène ouverte.
  final String? premier;

  static Future<void> ouvrir(BuildContext context, {String? dossier, String? premier}) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => EcranConflits(dossier: dossier, premier: premier),
    ),
  );

  @override
  State<EcranConflits> createState() => _EcranConflitsState();
}

class _EcranConflitsState extends State<EcranConflits> {
  List<Conflit>? _conflits;
  int _courant = 0;
  bool _occupe = false;

  @override
  void initState() {
    super.initState();
    _charger(premier: widget.premier);
  }

  Future<void> _charger({String? premier}) async {
    final l = await listerConflits(widget.dossier);
    if (!mounted) return;
    setState(() {
      _conflits = l;
      final i = premier == null ? -1 : l.indexWhere((c) => c.copie == premier);
      _courant = i >= 0 ? i : _courant.clamp(0, l.isEmpty ? 0 : l.length - 1);
    });
  }

  Future<void> _choisir(Conflit c, {required bool copie}) async {
    setState(() => _occupe = true);
    final messager = ScaffoldMessenger.of(context);
    try {
      if (copie) {
        await garderCopie(c);
      } else {
        await garderOriginal(c);
      }
      messager.showSnackBar(
        const SnackBar(
          content: Text(
            'C\'est réglé. La version écartée est rangée dans le dossier de l\'application '
            '(versions-ecartees), au cas où.',
          ),
        ),
      );
    } catch (e) {
      messager.showSnackBar(SnackBar(content: Text('Erreur : $e')));
    }
    await _charger();
    if (mounted) setState(() => _occupe = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = _conflits;
    return Scaffold(
      appBar: AppBar(title: const Text('Conflits de synchronisation')),
      body: l == null
          ? const Center(child: CircularProgressIndicator())
          : l.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Aucun conflit : tous les fichiers sont réglés.', textAlign: TextAlign.center),
              ),
            )
          : LayoutBuilder(
              builder: (context, contraintes) {
                final comparaison = _Comparaison(
                  key: ValueKey(l[_courant].copie),
                  conflit: l[_courant],
                  occupe: _occupe,
                  onChoisir: (copie) => _choisir(l[_courant], copie: copie),
                );
                if (contraintes.maxWidth < 840) {
                  // Téléphone, tablette en portrait : choix du fichier en haut.
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: DropdownButton<int>(
                          isExpanded: true,
                          value: _courant,
                          items: [
                            for (var i = 0; i < l.length; i++)
                              DropdownMenuItem(
                                value: i,
                                child: Text('${l[i].relatif.replaceFirst(_marqueAffichage, '')} (${l[i].date})'),
                              ),
                          ],
                          onChanged: (i) => setState(() => _courant = i ?? 0),
                        ),
                      ),
                      Expanded(child: comparaison),
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 300,
                      child: ListView(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                            child: Text(
                              'Ces fichiers ont été modifiés sur cet appareil et dans le cloud. '
                              'Les deux versions ont été gardées. Choisissez celle à conserver.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          for (var i = 0; i < l.length; i++)
                            ListTile(
                              dense: true,
                              selected: i == _courant,
                              leading: const Icon(Icons.call_split, size: 20),
                              title: Text(nomDe(l[i].original)),
                              subtitle: Text('${_dossierDe(l[i].relatif)}\nconflit du ${l[i].date}'),
                              isThreeLine: true,
                              onTap: () => setState(() => _courant = i),
                            ),
                        ],
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: comparaison),
                  ],
                );
              },
            ),
    );
  }

  String _dossierDe(String relatif) {
    final i = relatif.lastIndexOf(RegExp(r'[\\/]'));
    return i < 0 ? 'Dossier des romans' : relatif.substring(0, i);
  }
}

final _marqueAffichage = RegExp(r' \(conflit [^)]*\)');

String nomDe(String chemin) => chemin.split(RegExp(r'[\\/]')).last;

class _Version {
  _Version(this.texte, this.modifie);
  final String? texte;
  final DateTime? modifie;
}

Future<_Version> _lire(String chemin) async {
  final f = File(chemin);
  if (!await f.exists()) return _Version(null, null);
  try {
    return _Version(await f.readAsString(), await f.lastModified());
  } catch (_) {
    return _Version('(fichier non textuel, ${await f.length()} octets)', await f.lastModified());
  }
}

class _Comparaison extends StatefulWidget {
  const _Comparaison({super.key, required this.conflit, required this.occupe, required this.onChoisir});

  final Conflit conflit;
  final bool occupe;
  final void Function(bool copie) onChoisir;

  @override
  State<_Comparaison> createState() => _ComparaisonState();
}

class _ComparaisonState extends State<_Comparaison> {
  _Version? _original;
  _Version? _copie;

  @override
  void initState() {
    super.initState();
    Future.wait([_lire(widget.conflit.original), _lire(widget.conflit.copie)]).then((v) {
      if (mounted) {
        setState(() {
          _original = v[0];
          _copie = v[1];
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final o = _original, c = _copie;
    if (o == null || c == null) return const Center(child: CircularProgressIndicator());
    final lo = (o.texte ?? '').split('\n'), lc = (c.texte ?? '').split('\n');
    final diffO = lignesDifferentes(lo, lc), diffC = lignesDifferentes(lc, lo);
    final plusRecente = (o.modifie != null && c.modifie != null) ? (c.modifie!.isAfter(o.modifie!) ? 1 : 0) : -1;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(nomDe(widget.conflit.original), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('Les passages qui diffèrent sont surlignés.', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          Expanded(
            child: Flex(
              direction: MediaQuery.sizeOf(context).width < 700 ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _Colonne(
                    titre: 'Version sous le nom d\'origine',
                    version: o,
                    lignes: lo,
                    differentes: diffO,
                    plusRecente: plusRecente == 0,
                    bouton: o.texte == null ? null : 'Garder cette version',
                    onGarder: widget.occupe ? null : () => widget.onChoisir(false),
                  ),
                ),
                const SizedBox(width: 12, height: 12),
                Expanded(
                  child: _Colonne(
                    titre: 'Copie « conflit du ${widget.conflit.date} »',
                    version: c,
                    lignes: lc,
                    differentes: diffC,
                    plusRecente: plusRecente == 1,
                    bouton: 'Garder cette version',
                    onGarder: widget.occupe ? null : () => widget.onChoisir(true),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Colonne extends StatelessWidget {
  const _Colonne({
    required this.titre,
    required this.version,
    required this.lignes,
    required this.differentes,
    required this.plusRecente,
    required this.bouton,
    required this.onGarder,
  });

  final String titre;
  final _Version version;
  final List<String> lignes;
  final Set<int> differentes;
  final bool plusRecente;
  final String? bouton;
  final VoidCallback? onGarder;

  String _date(DateTime t) =>
      '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}/${t.year} '
      'à ${t.hour.toString().padLeft(2, '0')}h${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fond = theme.brightness == Brightness.dark ? const Color(0xFF5A4A00) : const Color(0xFFFFF59D);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(titre, style: theme.textTheme.titleSmall),
            Text(
              version.modifie == null
                  ? 'Fichier absent'
                  : 'Modifiée le ${_date(version.modifie!)}${plusRecente ? ' · la plus récente' : ''}',
              style: theme.textTheme.bodySmall?.copyWith(color: plusRecente ? theme.colorScheme.primary : null),
            ),
            const Divider(),
            Expanded(
              child: version.texte == null
                  ? const Center(child: Text('Le fichier d\'origine n\'existe plus.'))
                  : SingleChildScrollView(
                      child: SelectionArea(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < lignes.length; i++)
                              Container(
                                color: differentes.contains(i) ? fond : null,
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                child: Text(lignes[i].isEmpty ? ' ' : lignes[i]),
                              ),
                          ],
                        ),
                      ),
                    ),
            ),
            if (bouton != null) ...[
              const SizedBox(height: 8),
              FilledButton.icon(onPressed: onGarder, icon: const Icon(Icons.check), label: Text(bouton!)),
            ],
          ],
        ),
      ),
    );
  }
}
