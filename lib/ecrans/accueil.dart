import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../src/rust/api/projet.dart';
import '../stockage.dart';
import 'projet.dart';
import 'reglages.dart';
import 'saisie.dart';

/// Premier écran : liste des romans, création, ouverture, exemple.
class EcranAccueil extends StatefulWidget {
  const EcranAccueil({super.key});

  @override
  State<EcranAccueil> createState() => _EcranAccueilState();
}

class _EcranAccueilState extends State<EcranAccueil> {
  List<ProjetResume> _projets = [];
  String _dossier = '';
  bool _charge = false;

  @override
  void initState() {
    super.initState();
    _rafraichir();
  }

  Future<void> _rafraichir() async {
    final d = await dossierRomans();
    final projets = await listerProjets(dossier: d.path);
    if (!mounted) return;
    setState(() {
      _dossier = d.path;
      _projets = projets;
      _charge = true;
    });
  }

  Future<void> _ouvrir(String racine) async {
    try {
      final projet = await ouvrirRoman(racine);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EcranProjet(projetInitial: projet)));
      _rafraichir();
    } catch (e) {
      _erreur(e);
    }
  }

  Future<void> _nouveau() async {
    final titre = await demanderTexte(context, titre: 'Nouveau roman', libelle: 'Titre', valeur: 'Mon roman');
    if (titre == null) return;
    try {
      final projet = await creerRoman('$_dossier${Platform.pathSeparator}${nomDeDossier(titre)}', titre);
      await _ouvrir(projet.racine);
    } catch (e) {
      _erreur(e);
    }
  }

  Future<void> _ouvrirAutre() async {
    final dossier = await getDirectoryPath(confirmButtonText: 'Ouvrir');
    if (dossier != null) await _ouvrir(dossier);
  }

  Future<void> _exemple() async {
    try {
      await _ouvrir(await installerExemple());
    } catch (e) {
      _erreur(e);
    }
  }

  void _erreur(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur : $e')));
  }

  @override
  Widget build(BuildContext context) {
    final texte = Theme.of(context).textTheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton.small(
        tooltip: 'Réglages',
        onPressed: () async {
          await EcranReglages.ouvrir(context);
          _rafraichir();
        },
        child: const Icon(Icons.settings_outlined),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 32),
                Row(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset('assets/icone.png', width: 64, height: 64),
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: Text('Atelier Roman', style: texte.displaySmall?.copyWith(fontFamily: 'serif'))),
                ]),
                const SizedBox(height: 8),
                Text('Vos romans sont de simples fichiers, rangés dans $_dossier', style: texte.bodyMedium),
                const SizedBox(height: 24),
                Wrap(spacing: 12, runSpacing: 12, children: [
                  FilledButton.icon(onPressed: _nouveau, icon: const Icon(Icons.add), label: const Text('Nouveau roman')),
                  if (!Platform.isAndroid && !Platform.isIOS)
                    OutlinedButton.icon(onPressed: _ouvrirAutre, icon: const Icon(Icons.folder_open), label: const Text('Ouvrir un dossier…')),
                  OutlinedButton.icon(onPressed: _exemple, icon: const Icon(Icons.menu_book), label: const Text("Roman d'exemple")),
                ]),
                const SizedBox(height: 32),
                Text('Mes romans', style: texte.titleMedium),
                const SizedBox(height: 8),
                if (_charge && _projets.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text("Aucun roman pour l'instant. Créez-en un, ou ouvrez le roman d'exemple."),
                  ),
                for (final p in _projets)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.book_outlined),
                      title: Text(p.titre),
                      subtitle: Text(p.racine, maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () => _ouvrir(p.racine),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
