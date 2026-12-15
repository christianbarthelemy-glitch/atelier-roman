# Atelier Roman

Logiciel d'écriture de romans pour Linux, Windows, macOS, iOS et Android : manuscrit découpé en chapitres et scènes, fiches entièrement configurables (personnages, lieux…), images au milieu du texte liées à une fiche, et synchronisation via le cloud de votre choix.

![Éditeur](docs/captures/editeur.png)

## Principes

- **Vos textes sont de simples fichiers.** Un roman est un dossier de fichiers Markdown, lisibles sans le logiciel et faciles à synchroniser (Dropbox, OneDrive, Google Drive, Nextcloud, Syncthing…).
- **Fiches configurables.** Chaque type de fiche est décrit par un modèle `modeles/<type>.schema.json` ; le formulaire est généré à partir de ce modèle.
- **Images liées.** Une image insérée dans le texte garde un lien vers sa fiche : `![Alice sur le quai](medias/alice.png){fiche=fiches/personnages/alice.md}`.

## Format d'un projet

```
MonRoman/
  projet.json                  titre, langue, version du format
  manuscrit/
    01-larrivee/
      _chapitre.md             titre du chapitre
      001-le-quai.md           une scène : en-tête YAML + texte Markdown
  fiches/personnages/alice.md  en-tête YAML = champs de la fiche, corps = notes
  modeles/personnages.schema.json
  medias/alice.png
  .cache/                      index local, jamais synchronisé
```

Un exemple complet se trouve dans [`exemples/Le Port des Brumes`](exemples/Le%20Port%20des%20Brumes).

## Architecture

| Dossier | Rôle |
| --- | --- |
| `noyau/` | Cœur en Rust, indépendant de Tauri : format de projet, lecture/écriture atomique, fiches, médias. Testé seul. |
| `src-tauri/` | Coquille Tauri 2 : expose le cœur à l'interface (commandes), fenêtres, dialogues. |
| `src/` | Interface en TypeScript + Svelte 5, éditeur TipTap 3 (ProseMirror). |
| `src/lib/image-fiche.ts` | Le bloc « image de fiche » de l'éditeur et sa syntaxe Markdown. |

## Installation et lancement

Le logiciel est encore un prototype : on le lance depuis son code source. Il faut installer une fois quelques outils (les « prérequis »), puis deux commandes suffisent. Comptez 15 à 30 minutes la première fois, surtout pour les téléchargements.

Outils communs à tous les systèmes :

| Outil | Rôle |
| --- | --- |
| [Git](https://git-scm.com/) | Récupérer le code depuis GitHub |
| [Node.js](https://nodejs.org/) 22 ou plus (version LTS) | Construire l'interface |
| [Rust](https://www.rust-lang.org/fr/tools/install) (via rustup) | Compiler le cœur de l'application |
| Les bibliothèques système de Tauri | Afficher la fenêtre (détails par système ci-dessous) |

### Linux

**1. Bibliothèques système** (une seule des commandes suivantes, selon votre distribution) :

Ubuntu, Debian, Linux Mint, Pop!_OS :

```bash
sudo apt update
sudo apt install -y git libwebkit2gtk-4.1-dev build-essential curl wget file \
  libxdo-dev libssl-dev libayatana-appindicator3-dev librsvg2-dev
```

Fedora :

```bash
sudo dnf install -y git webkit2gtk4.1-devel openssl-devel curl wget file \
  libappindicator-gtk3-devel librsvg2-devel libxdo-devel
sudo dnf group install -y "c-development"
```

Arch, Manjaro :

```bash
sudo pacman -S --needed git webkit2gtk-4.1 base-devel curl wget file openssl \
  appmenu-gtk-module libappindicator-gtk3 librsvg xdotool
```

openSUSE :

```bash
sudo zypper in git webkit2gtk3-devel libopenssl-devel curl wget file libappindicator3-1 librsvg-devel
sudo zypper in -t pattern devel_basis
```

**2. Rust**, puis fermez et rouvrez le terminal :

```bash
curl --proto '=https' --tlsv1.2 https://sh.rustup.rs -sSf | sh
```

**3. Node.js** : la version des dépôts est souvent trop ancienne. Le plus simple est [nvm](https://github.com/nvm-sh/nvm) :

```bash
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/master/install.sh | bash
# fermez et rouvrez le terminal, puis :
nvm install --lts
```

### Windows 10 et 11

Ouvrez **PowerShell** (menu Démarrer, tapez « PowerShell ») et lancez ces commandes une par une. Acceptez les fenêtres d'autorisation qui s'affichent.

```powershell
# 1. Outils de compilation C++ de Microsoft (téléchargement d'environ 2 Go)
winget install Microsoft.VisualStudio.2022.BuildTools --override "--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"

# 2. Rust, Node.js et Git
winget install Rustlang.Rustup
winget install OpenJS.NodeJS.LTS
winget install Git.Git
```

Fermez puis rouvrez PowerShell, et vérifiez que Rust utilise bien la chaîne de compilation Microsoft :

```powershell
rustup default stable-msvc
```

WebView2, le moteur d'affichage, est déjà présent sur Windows 10 (version 1803 et après) et Windows 11. Sinon, installez-le depuis la [page WebView2 de Microsoft](https://developer.microsoft.com/fr-fr/microsoft-edge/webview2/) (« Evergreen Bootstrapper »).

Si `winget` n'est pas reconnu, installez « App Installer » depuis le Microsoft Store, ou téléchargez chaque outil depuis son site : [Build Tools](https://visualstudio.microsoft.com/fr/visual-cpp-build-tools/) (cochez « Développement Desktop en C++ »), [Rust](https://www.rust-lang.org/fr/tools/install), [Node.js](https://nodejs.org/), [Git](https://git-scm.com/download/win).

### macOS

Ouvrez le **Terminal** (Applications → Utilitaires) :

```bash
# 1. Outils de développement d'Apple (une fenêtre s'ouvre, cliquez sur « Installer »)
xcode-select --install

# 2. Homebrew, le gestionnaire de paquets
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# 3. Node.js
brew install node

# 4. Rust, puis fermez et rouvrez le Terminal
curl --proto '=https' --tlsv1.2 https://sh.rustup.rs -sSf | sh
```

### Récupérer le code et lancer le logiciel (tous systèmes)

Le dépôt est privé : Git vous demandera de vous connecter à GitHub lors du premier `git clone`. Sous Windows et macOS, une fenêtre de connexion s'ouvre ; sous Linux, le plus simple est d'installer [GitHub CLI](https://cli.github.com/) puis de lancer `gh auth login`. Vous pouvez aussi utiliser [GitHub Desktop](https://desktop.github.com/) pour cloner le dépôt.

```bash
git clone https://github.com/christianbarthelemy-glitch/atelier-roman.git
cd atelier-roman
npm install          # une seule fois, puis après chaque mise à jour du code
npm run tauri dev    # lance le logiciel
```

Le premier lancement compile le cœur Rust et prend plusieurs minutes ; les suivants sont rapides. Pour essayer tout de suite, cliquez sur **Ouvrir un dossier…** et choisissez `exemples/Le Port des Brumes` dans le dossier du code.

Pour récupérer les dernières modifications plus tard :

```bash
git pull
npm install
npm run tauri dev
```

### Créer un installateur

```bash
npm run tauri build
```

L'installateur apparaît dans `src-tauri/target/release/bundle/` : `.msi` et `.exe` sous Windows, `.dmg` et `.app` sous macOS, `.deb`, `.rpm` et `.AppImage` sous Linux. Chaque système ne produit que ses propres installateurs.

Sous Windows, la création du `.msi` demande d'activer la fonctionnalité VBSCRIPT : Paramètres → Applications → Fonctionnalités facultatives → Plus de fonctionnalités Windows.

### Android (expérimental)

1. Installez [Android Studio](https://developer.android.com/studio).
2. Dans Android Studio, ouvrez **SDK Manager** et installez : Android SDK Platform, Android SDK Platform-Tools, NDK (Side by side), Android SDK Build-Tools et Android SDK Command-line Tools.
3. Déclarez les variables d'environnement :

   Linux (à ajouter dans `~/.bashrc`) :

   ```bash
   export JAVA_HOME=/opt/android-studio/jbr
   export ANDROID_HOME="$HOME/Android/Sdk"
   export NDK_HOME="$ANDROID_HOME/ndk/$(ls -1 $ANDROID_HOME/ndk)"
   ```

   macOS (à ajouter dans `~/.zshrc`) :

   ```bash
   export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
   export ANDROID_HOME="$HOME/Library/Android/sdk"
   export NDK_HOME="$ANDROID_HOME/ndk/$(ls -1 $ANDROID_HOME/ndk)"
   ```

   Windows (PowerShell) :

   ```powershell
   [System.Environment]::SetEnvironmentVariable("JAVA_HOME", "C:\Program Files\Android\Android Studio\jbr", "User")
   [System.Environment]::SetEnvironmentVariable("ANDROID_HOME", "$env:LocalAppData\Android\Sdk", "User")
   $VERSION = Get-ChildItem -Name "$env:LocalAppData\Android\Sdk\ndk" | Select-Object -Last 1
   [System.Environment]::SetEnvironmentVariable("NDK_HOME", "$env:LocalAppData\Android\Sdk\ndk\$VERSION", "User")
   ```

4. Ajoutez les cibles Rust, préparez le projet Android puis lancez-le sur un téléphone branché en USB (mode développeur activé) ou sur un émulateur :

   ```bash
   rustup target add aarch64-linux-android armv7-linux-androideabi i686-linux-android x86_64-linux-android
   npm run tauri android init
   npm run tauri android dev
   ```

### iOS (expérimental, Mac obligatoire)

1. Installez **Xcode** complet depuis le Mac App Store et lancez-le une fois.
2. Dans le Terminal :

   ```bash
   rustup target add aarch64-apple-ios x86_64-apple-ios aarch64-apple-ios-sim
   brew install cocoapods
   npm run tauri ios init
   npm run tauri ios dev
   ```

Installer l'application sur un vrai iPhone demande un compte Apple Developer ; le simulateur d'Xcode fonctionne sans.

Sur mobile, la sélection d'un dossier de projet n'est pas encore adaptée : elle arrivera avec la synchronisation intégrée.

### En cas de problème

| Symptôme | Solution |
| --- | --- |
| `npm` ou `cargo` : « commande introuvable » | Fermez et rouvrez le terminal après l'installation ; sinon réinstallez l'outil |
| Linux : erreur mentionnant `webkit2gtk` ou `javascriptcoregtk` | Les bibliothèques système de l'étape 1 manquent |
| Linux : fenêtre blanche ou vide | Lancez `WEBKIT_DISABLE_DMABUF_RENDERER=1 npm run tauri dev` |
| Windows : `link.exe not found` | Les Build Tools C++ manquent, ou `rustup default stable-msvc` n'a pas été lancé |
| Le premier lancement semble bloqué sur « Compiling » | C'est normal : la première compilation prend plusieurs minutes |

## Développement

```bash
npm test             # tests de l'éditeur (Markdown, images liées)
npm run test:rust    # tests du cœur Rust
npm run check        # vérification TypeScript et Svelte
```

## État du prototype

Fait : création et ouverture de projet, chapitres et scènes, éditeur avec enregistrement automatique, fiches générées depuis leur modèle, images importées et liées aux fiches, comptage de mots.

À venir : synchronisation intégrée (Apache OpenDAL) et gestion des conflits, index SQLite (recherche, apparitions d'une fiche), éditeur de modèles de fiches, réorganisation par glisser-déposer, export DOCX/EPUB/PDF, versions mobiles.
