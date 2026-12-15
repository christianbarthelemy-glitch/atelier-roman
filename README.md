# Atelier Roman

Logiciel d'écriture de romans pour **Linux**, **Windows** et **Android** (téléphone et tablette) : manuscrit découpé en chapitres et scènes, fiches entièrement configurables (personnages, lieux…), images au milieu du texte liées à une fiche, dictée vocale sur Android.

![L'éditeur sous Linux](docs/captures/editeur.png)

> **Prototype.** Cette version sert à essayer l'écriture au clavier et la dictée sur vos appareils. La synchronisation avec Google Drive ou Nextcloud n'existe pas encore : chaque appareil garde ses propres romans pour l'instant.

## Sommaire

1. [Installer la version de test sur Android](#1-installer-la-version-de-test-sur-android)
2. [Installer la version de test sur Ubuntu](#2-installer-la-version-de-test-sur-ubuntu)
3. [Installer la version de test sur Windows](#3-installer-la-version-de-test-sur-windows)
4. [Premiers pas](#4-premiers-pas)
5. [Préparer un ordinateur Ubuntu pour développer](#5-préparer-un-ordinateur-ubuntu-pour-développer)
6. [Format des romans et architecture](#6-format-des-romans-et-architecture)
7. [En cas de problème](#7-en-cas-de-problème)

Les versions prêtes à installer se trouvent dans la page **[Releases](https://github.com/christianbarthelemy-glitch/atelier-roman/releases)** du dépôt. Le dépôt étant privé, il faut être connecté à votre compte GitHub pour les télécharger.

---

## 1. Installer la version de test sur Android

Testé pour Google Pixel 10 et Samsung Galaxy Tab S8 (et tout appareil Android 64 bits récent).

**Étape 1 : télécharger l'application.**

1. Sur le téléphone ou la tablette, ouvrez **Chrome** et allez sur [github.com](https://github.com). Connectez-vous à votre compte GitHub si ce n'est pas déjà fait.
2. Ouvrez la page [Releases](https://github.com/christianbarthelemy-glitch/atelier-roman/releases) du dépôt.
3. Dans la version la plus récente, section **Assets**, touchez **`atelier-roman-android.apk`**. Chrome peut avertir que « ce type de fichier peut être dangereux » : touchez **Télécharger quand même**.

**Étape 2 : l'installer.**

1. À la fin du téléchargement, touchez **Ouvrir** (ou ouvrez l'application **Fichiers** → **Téléchargements** → `atelier-roman-android.apk`).
2. Android indique que Chrome n'est pas autorisé à installer des applications : touchez **Paramètres**, activez **Autoriser cette source**, puis revenez en arrière.
3. Touchez **Installer**.
4. Si **Play Protect** affiche « Application non vérifiée » : touchez **Plus de détails** → **Installer quand même**. C'est normal pour une application qui ne vient pas du Play Store.

Vérification : l'icône **Atelier Roman** apparaît parmi vos applications.

**Étape 3 : préparer la dictée hors ligne (recommandé).**

La dictée utilise la reconnaissance vocale de votre appareil. Pour qu'elle fonctionne sans connexion, installez le français :

- **Pixel 10** : **Paramètres** → **Système** → **Langues** → **Reconnaissance vocale sur l'appareil** → ajoutez **Français (France)**.
- **Galaxy Tab S8** : la reconnaissance passe par les services vocaux de Google. Dans **Paramètres** → **Gestion globale** → **Liste et paramètres du clavier**, vérifiez que la **Saisie vocale Google** est présente ; dans ses paramètres, ouvrez **Reconnaissance vocale hors connexion** et téléchargez **Français**.

Les intitulés exacts peuvent varier selon la version d'Android.

**Mettre à jour plus tard :** téléchargez le nouvel `atelier-roman-android.apk` et installez-le par-dessus. Vos romans sont conservés. Si Android refuse (« conflit avec un package existant »), ne désinstallez pas sans lire la remarque ci-dessous.

> **Important tant que la synchronisation n'existe pas :** sur Android, les romans sont rangés dans l'espace privé de l'application. **Désinstaller l'application efface vos romans.** Pour l'instant, servez-vous de la version Android pour des essais.

## 2. Installer la version de test sur Ubuntu

Fonctionne sur Ubuntu 22.04 et plus récent, ainsi que Debian 12, Linux Mint 21 et plus récents.

1. Dans votre navigateur, connecté à GitHub, ouvrez la page [Releases](https://github.com/christianbarthelemy-glitch/atelier-roman/releases) et téléchargez **`atelier-roman_…_amd64.deb`**. Il arrive dans votre dossier **Téléchargements**.
2. Ouvrez un terminal (**Ctrl + Alt + T**) et tapez :

   ```bash
   cd ~/Téléchargements
   sudo apt install ./atelier-roman_*_amd64.deb
   ```

   `sudo` demande votre mot de passe de session : rien ne s'affiche pendant la saisie, c'est normal. Tapez-le puis **Entrée**.

3. Vérifiez :

   ```bash
   dpkg -s atelier-roman | grep -E 'Status|Version'
   ```

   Résultat attendu :

   ```
   Status: install ok installed
   Version: 0.4.0
   ```

4. Lancez **Atelier Roman** depuis le menu des applications (touche **Super**, tapez « Atelier »), ou dans le terminal :

   ```bash
   atelier-roman
   ```

**Mettre à jour plus tard :** téléchargez le nouveau `.deb` et refaites l'étape 2 (apt remplace l'ancienne version, vos romans ne sont pas touchés). **Désinstaller :** `sudo apt remove atelier-roman` (vos romans, dans `~/Documents/Romans`, ne sont pas touchés).

Autres distributions : téléchargez `atelier-roman-…-linux-x64.tar.gz`, décompressez-le, puis lancez `bundle/atelier_roman`. Il faut la bibliothèque GTK 3 (presque toujours déjà installée).

## 3. Installer la version de test sur Windows

1. Connecté à GitHub, téléchargez **`atelier-roman-windows-x64.zip`** depuis la page [Releases](https://github.com/christianbarthelemy-glitch/atelier-roman/releases).
2. Clic droit sur le fichier → **Extraire tout…** → **Extraire**.
3. Dans le dossier extrait, double-cliquez sur **`atelier_roman.exe`**.
4. Si Windows affiche « Windows a protégé votre ordinateur » : cliquez sur **Informations complémentaires** → **Exécuter quand même**.

Vos romans sont rangés dans **Documents\Romans**.

## 4. Premiers pas

- **Roman d'exemple** : sur l'écran d'accueil, touchez **Roman d'exemple** pour ouvrir « Le Port des Brumes », avec un personnage, un lieu et une image liée.
- **Nouveau roman** : donnez-lui un titre ; un premier chapitre et une première scène sont créés.
- **Chapitres et scènes** : boutons **+** dans le panneau de gauche. Sur téléphone, le panneau s'ouvre avec le bouton ☰ en haut à gauche.
- **Fiches** : boutons **+** à côté de « Personnages » ou « Lieux ». Les champs proposés viennent du modèle de la fiche (voir [section 6](#6-format-des-romans-et-architecture)).
- **Image d'une fiche dans le texte** : bouton 🖼️ de la barre d'outils, puis choisissez la fiche. Si elle n'a pas encore d'image, choisissez-en une : elle est aussi ajoutée à la fiche. Touchez le nom sous l'image pour ouvrir la fiche.
- **Dictée (Android)** : touchez le **micro**, autorisez l'accès au micro la première fois, puis parlez. Le texte s'insère à l'endroit du curseur. La dictée continue après chaque pause ; touchez à nouveau le micro pour l'arrêter. Vous pouvez dicter la ponctuation : « virgule », « point » (en fin de phrase), « point d'interrogation », « point d'exclamation », « deux points », « point virgule », « points de suspension », « ouvrez les guillemets », « fermez les guillemets », « à la ligne ».
- **Description et objectifs du chapitre** : au-dessus du texte, deux cadres « Description du chapitre » et « Objectifs du récit ». Le petit bouton ⌃ à droite du titre du chapitre les masque ou les affiche.
- **Barre d'outils** : annuler/rétablir, gras, italique, souligné, barré, alignements (gauche, centré, droite, justifié), style du paragraphe (Normal, Titre 1 à 3, Citation), listes numérotées et à puces, séparateur de scène ⁂, surligneur, effacer la mise en forme, image d'une fiche, **Aa** (police et taille), recherche.
- **Correcteur orthographique** : les mots inconnus sont soulignés en rouge ondulé. **Clic droit** sur un mot souligné : choisissez une proposition de remplacement, ou **Ajouter au dictionnaire**. Les noms de vos fiches (personnages, lieux…) sont acceptés automatiquement. Il vérifie l'orthographe des mots, pas la grammaire ni les accords. Désactivable dans Réglages → Écriture, où vous pouvez aussi retirer des mots de votre dictionnaire personnel.
- **Analyse du manuscrit** (en bas du panneau de gauche) : nombre de mots ou de signes par chapitre ou par scène, moyenne, chapitre le plus long, part des dialogues, et répartition estimée entre dialogues, action, narration et description (expliquée en bas de l'écran). Touchez une ligne pour le détail, ✎ pour l'ouvrir dans l'éditeur.
- **Réglages** : bouton ⚙ **Réglages** en bas du panneau de gauche (ou en bas à gauche de l'accueil) :
  - **Apparence** : thème clair, sombre ou celui du système ; couleur du fond et de la page ; taille de l'interface.
  - **Écriture** : police, taille du texte, interligne, avec un aperçu.
  - **Sauvegarde** : dossier où sont rangés les romans (choisissez par exemple un dossier synchronisé Nextcloud) ; sauvegarde automatique oui/non et fréquence (dès une pause de frappe, ou toutes les 1, 2, 5, 10, 15 ou 30 minutes). Sans sauvegarde automatique, enregistrez avec **Ctrl + S** ou le bouton **Enregistrer** ; le texte est quand même enregistré quand vous changez de scène, pour ne rien perdre.
  - **Modèles de fiches** : voir ci-dessous.
- **Modèles de fiches** (Réglages → Modèles de fiches) : chaque type de fiche (Personnages, Lieux…) a une liste de champs. Pour chaque champ : son **nom**, une **explication** affichée sous le champ, et son **type** : texte court, texte long, nombre, date, case à cocher, liste de choix (un choix par ligne), image, lien vers une autre fiche. Glissez la poignée ≡ pour changer l'ordre ; **Nouveau type de fiche** pour créer par exemple « Objets » ou « Époques ».
  - **Application** : modèles communs à tous vos romans (dossier `_modeles` à côté de vos romans).
  - **Ce roman** (quand un roman est ouvert) : enregistrer un modèle ici crée une version propre à ce roman, dans son dossier `modeles/`, qui remplace celle de l'application pour ce roman seulement. **Revenir au modèle de l'application** l'efface.

> Si vous aviez installé le roman d'exemple avec la version 0.2.0, ses modèles sont considérés comme « propres au roman ». Pour qu'il utilise ceux de l'application : Réglages → Modèles de fiches → Ce roman → choisissez le modèle → **Revenir au modèle de l'application**.

## 5. Préparer un ordinateur Ubuntu pour développer

Cette partie ne sert que pour modifier le logiciel ou le compiler soi-même. Comptez 30 à 45 minutes la première fois.

Quelques conventions :

- Copiez-collez les commandes des blocs gris dans un terminal, **une ligne ou un bloc à la fois**, puis **Entrée**.
- Une ligne qui commence par `#` est un commentaire : rien à taper.
- Quand une étape dit **« fermez et rouvrez le terminal »**, faites-le vraiment, sinon la commande suivante répondra `command not found`.

### Étape 1 : outils système

```bash
sudo apt update
sudo apt install -y git curl unzip xz-utils zip clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev
```

L'installation est finie quand l'invite du terminal (`vous@machine:~$`) réapparaît.

### Étape 2 : Rust

```bash
curl --proto '=https' --tlsv1.2 https://sh.rustup.rs -sSf | sh
```

Le programme affiche un menu qui se termine par :

```
1) Proceed with standard installation (default - just press enter)
2) Customize installation
3) Cancel installation
>
```

Appuyez sur **Entrée**. Quand il affiche `Rust is installed now. Great!`, rendez Rust disponible dans ce terminal et vérifiez :

```bash
. "$HOME/.cargo/env"
rustc --version
```

Résultat attendu : `rustc 1.97.0 (…)` ou un numéro plus récent.

### Étape 3 : Flutter

```bash
cd ~
curl -LO https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.50.3-stable.tar.xz
tar -xf flutter_linux_3.50.3-stable.tar.xz
echo 'export PATH="$HOME/flutter/bin:$PATH"' >> ~/.bashrc
```

Le téléchargement fait environ 1 Go. **Fermez le terminal et rouvrez-en un nouveau**, puis :

```bash
flutter --version
```

Résultat attendu (la première fois, Flutter prépare ses outils pendant une minute) :

```
Flutter 3.50.3 • channel stable • …
```

Puis :

```bash
flutter doctor
```

Résultat attendu : une ligne `[✓] Linux toolchain - develop for Linux desktop`. Les lignes concernant Android ou Chrome peuvent être en erreur : elles ne gênent pas pour Linux.

### Étape 4 : connexion à GitHub

Le dépôt est privé : Git doit pouvoir s'identifier.

```bash
sudo apt install -y gh
gh auth login
```

Répondez avec les flèches et **Entrée** :

1. `Where do you use GitHub?` → **GitHub.com**
2. `What is your preferred protocol for Git operations?` → **HTTPS**
3. `Authenticate Git with your GitHub credentials?` → **Yes**
4. `How would you like to authenticate GitHub CLI?` → **Login with a web browser**
5. Notez le code à 8 caractères, appuyez sur **Entrée** : le navigateur s'ouvre. Collez le code et autorisez.

Résultat attendu : `✓ Logged in as votre-identifiant`.

### Étape 5 : récupérer le code et lancer le logiciel

```bash
cd ~
git clone https://github.com/christianbarthelemy-glitch/atelier-roman.git
cd atelier-roman
flutter run -d linux
```

Résultat attendu : `Cloning into 'atelier-roman'...` puis, après `flutter run`, de nombreuses lignes. **Le premier lancement prend 5 à 10 minutes** : Flutter télécharge ses composants et compile le cœur Rust. La fenêtre **Atelier Roman** s'ouvre ensuite. Pour quitter, fermez la fenêtre ou tapez `q` dans le terminal.

Pour récupérer les dernières modifications plus tard :

```bash
cd ~/atelier-roman
git pull
flutter run -d linux
```

### Étape 6 (facultative) : lancer sur votre téléphone ou tablette depuis Ubuntu

1. Installez [Android Studio](https://developer.android.com/studio), lancez-le une fois et laissez l'assistant installer le SDK Android.
2. Acceptez les licences : `flutter doctor --android-licenses` (répondez `y` à chaque question).
3. Sur l'appareil : **Paramètres** → **À propos du téléphone** → touchez 7 fois **Numéro de build** pour activer les options pour les développeurs ; puis **Système** → **Options pour les développeurs** → activez **Débogage USB**.
4. Branchez l'appareil en USB, acceptez l'autorisation qui s'affiche dessus, puis :

   ```bash
   flutter devices     # l'appareil doit apparaître dans la liste
   flutter run         # choisissez l'appareil si on vous le demande
   ```

### Tests

```bash
flutter test                                  # éditeur : Markdown, images liées, ponctuation dictée
cargo test --manifest-path noyau/Cargo.toml   # cœur Rust : format des romans
flutter analyze                               # vérification du code
```

### Publier une nouvelle version de test

Les versions sont construites et publiées automatiquement par GitHub (Linux, Windows, Android) à chaque envoi sur la branche `main`, si le numéro de version a changé. Pour publier, augmentez la version dans `pubspec.yaml`, par exemple `version: 0.2.0+2` → `version: 0.2.1+3` (le nombre après `+` doit toujours augmenter, Android en a besoin), puis envoyez le changement sur `main`.

Une vingtaine de minutes plus tard, la nouvelle version apparaît dans **Releases**.

## 6. Format des romans et architecture

Un roman est un dossier de fichiers texte, lisibles sans le logiciel :

```
MonRoman/
  projet.json                      titre, langue, version du format
  manuscrit/
    01-larrivee/
      _chapitre.md                 titre, description et objectifs du chapitre
      001-le-quai.md               une scène : en-tête YAML + texte Markdown
  fiches/personnages/alice.md      en-tête YAML = champs de la fiche, corps = notes
  modeles/personnages.schema.json  (facultatif) modèle propre à ce roman
  medias/alice.png
```

Une image liée à une fiche s'écrit ainsi dans le texte :

```markdown
![Alice sur le quai](medias/alice.png){fiche=fiches/personnages/alice.md}
```

Les modèles de fiches de l'application sont dans le dossier `_modeles`, à côté des romans (`~/Documents/Romans/_modeles` par défaut). Ce sont de petits fichiers JSON, modifiables dans **Réglages → Modèles de fiches** ou à la main.

Mises en forme enregistrées dans le Markdown : `**gras**`, `*italique*`, `<u>souligné</u>`, `~~barré~~`, `==surligné==`, `## Titre`, `> citation`, `- puce`, `1. numéro`, `---` (séparateur), et l'alignement en fin de paragraphe : `{align=center}`, `{align=right}`, `{align=justify}`. Ces marques ne comptent pas dans le nombre de mots.

| Dossier | Rôle |
| --- | --- |
| `noyau/` | Cœur en Rust : format des romans, écritures sûres (jamais de fichier à moitié écrit), fiches, médias. Testé seul. |
| `rust/` | Pont entre le cœur Rust et l'interface ([flutter_rust_bridge](https://cjycode.com/flutter_rust_bridge/)). |
| `lib/` | Interface Flutter : écrans, éditeur [flutter_quill](https://pub.dev/packages/flutter_quill), dictée, conversion Markdown. |
| `outils/paquet-deb.sh` | Fabrication du paquet `.deb`. |
| `.github/workflows/construction.yml` | Tests, constructions Linux/Windows/Android et publication des versions. |

Après une modification de `rust/src/api/`, régénérez le pont : `cargo install flutter_rust_bridge_codegen` (une fois), puis `flutter_rust_bridge_codegen generate`.

Le correcteur utilise le dictionnaire français de Grammalecte (licence MPL 2.0, fichiers dans `rust/dictionnaires/`) et la bibliothèque [spellbook](https://crates.io/crates/spellbook), entièrement en Rust : rien à installer. L'icône de l'application est `assets/icone.png` (les icônes Android et Windows en sont tirées).

**À venir :** synchronisation Google Drive et Nextcloud, dictée hors ligne Whisper, chronologie, export DOCX/EPUB/PDF.

## 7. En cas de problème

| Symptôme | Solution |
| --- | --- |
| Android : « Application non installée » | Libérez de la place, puis réessayez. Si une ancienne version est installée et que le message parle de conflit, signalez-le avant de désinstaller (vos romans seraient effacés). |
| Android : la dictée ne démarre pas | Autorisez le micro : **Paramètres** → **Applications** → **Atelier Roman** → **Autorisations** → **Micro**. |
| Android : « Réseau indisponible » pendant la dictée | Installez le français hors ligne ([section 1, étape 3](#1-installer-la-version-de-test-sur-android)). |
| Ubuntu : `apt` répond `Unable to locate package` | Vérifiez que vous êtes dans le dossier **Téléchargements** et que le nom commence par `./`. |
| `rustc`, `flutter` ou `gh` : `command not found` | Fermez et rouvrez le terminal ; sinon refaites l'étape d'installation de cet outil. |
| `git clone` : `Repository not found` | La connexion à GitHub n'est pas faite : relancez `gh auth login`. |
| `flutter run` semble bloqué sur « Building » | C'est normal la première fois : comptez 5 à 10 minutes. |
| Ubuntu : à la fin de `apt install`, « Notification : … n'est pas accessible par l'utilisateur « _apt » » | Ce n'est pas une erreur : apt a simplement lu le fichier en tant qu'administrateur. L'installation a réussi. |
| Une police choisie dans les réglages ne change rien | Elle n'est pas installée sur cet appareil : choisissez-en une autre (sous Ubuntu, `fc-list : family \| sort -u` liste les polices installées). |
