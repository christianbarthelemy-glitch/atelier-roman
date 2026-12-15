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

Le logiciel est encore un prototype : on le lance depuis son code source. Il faut d'abord installer une fois quelques outils, puis récupérer le code et lancer le logiciel. Comptez 20 à 40 minutes la première fois, surtout à cause des téléchargements.

Suivez **uniquement la partie de votre système** (Linux, Windows ou macOS), dans l'ordre, puis passez à [Récupérer le code et lancer le logiciel](#récupérer-le-code-et-lancer-le-logiciel-tous-systèmes).

Quelques conventions :

- Les blocs gris contiennent des commandes à **copier-coller dans un terminal**, puis valider avec **Entrée**. Copiez une ligne ou un bloc à la fois.
- Une ligne qui commence par `#` est un commentaire : il n'y a rien à taper.
- `sudo` demande votre mot de passe de session. Rien ne s'affiche pendant la saisie, c'est normal : tapez-le puis appuyez sur Entrée.
- Quand une étape dit **« fermez et rouvrez le terminal »**, faites-le vraiment : sinon la commande suivante répondra « commande introuvable ».

Ce qui sera installé :

| Outil | Rôle |
| --- | --- |
| [Git](https://git-scm.com/) | Récupérer le code depuis GitHub |
| [Node.js](https://nodejs.org/) 22 ou plus | Construire l'interface |
| [Rust](https://www.rust-lang.org/fr/tools/install) | Compiler le cœur de l'application |
| Bibliothèques système de Tauri | Afficher la fenêtre du logiciel |

### Linux

Ouvrez un **terminal** (sous Ubuntu : touches Ctrl + Alt + T).

#### Étape 1 : bibliothèques système

Choisissez **un seul** des blocs suivants, selon votre distribution.

Ubuntu, Debian, Linux Mint, Pop!_OS :

```bash
sudo apt update
sudo apt install -y git curl wget file build-essential libwebkit2gtk-4.1-dev libxdo-dev libssl-dev libayatana-appindicator3-dev librsvg2-dev
```

Fedora :

```bash
sudo dnf install -y git curl wget file webkit2gtk4.1-devel openssl-devel libappindicator-gtk3-devel librsvg2-devel libxdo-devel
sudo dnf group install -y "c-development"
```

Arch, Manjaro :

```bash
sudo pacman -S --needed git curl wget file base-devel webkit2gtk-4.1 openssl appmenu-gtk-module libappindicator-gtk3 librsvg xdotool
```

openSUSE :

```bash
sudo zypper in git curl wget file webkit2gtk3-devel libopenssl-devel libappindicator3-1 librsvg-devel
sudo zypper in -t pattern devel_basis
```

L'installation se termine quand l'invite du terminal (`vous@machine:~$`) réapparaît.

#### Étape 2 : Rust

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

Appuyez simplement sur **Entrée** (choix 1). Quand il affiche `Rust is installed now. Great!`, rendez Rust disponible dans ce terminal :

```bash
. "$HOME/.cargo/env"
```

Vérifiez :

```bash
rustc --version
cargo --version
```

Résultat attendu : deux lignes du type `rustc 1.97.0 (…)` et `cargo 1.97.0 (…)`. Le numéro exact importe peu.

#### Étape 3 : Node.js

La version de Node.js fournie par les distributions est souvent trop ancienne. On utilise donc **nvm**, qui installe la bonne version :

```bash
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/master/install.sh | bash
```

**Fermez le terminal et rouvrez-en un nouveau** (sinon : `nvm: command not found`). Puis :

```bash
nvm install --lts
```

Vérifiez :

```bash
node --version
npm --version
```

Résultat attendu : `v22.…` ou plus récent (par exemple `v26.15.0`) pour Node.js, et un numéro du type `11.21.3` pour npm.

#### Étape 4 : connexion à GitHub

Le dépôt est privé : Git doit pouvoir s'identifier auprès de GitHub. Le plus simple est l'outil officiel `gh`.

Ubuntu, Debian, Linux Mint, Pop!_OS : `sudo apt install -y gh`. Fedora : `sudo dnf install -y gh`. Arch : `sudo pacman -S github-cli`. Pour les autres, suivez les [instructions de GitHub CLI](https://github.com/cli/cli#installation).

```bash
gh auth login
```

Répondez aux questions avec les flèches et Entrée :

1. `Where do you use GitHub?` → **GitHub.com**
2. `What is your preferred protocol for Git operations?` → **HTTPS**
3. `Authenticate Git with your GitHub credentials?` → **Yes**
4. `How would you like to authenticate GitHub CLI?` → **Login with a web browser**
5. Notez le code à 8 caractères affiché, appuyez sur Entrée : le navigateur s'ouvre. Collez le code et autorisez.

Résultat attendu : `✓ Logged in as votre-identifiant`.

Passez maintenant à [Récupérer le code et lancer le logiciel](#récupérer-le-code-et-lancer-le-logiciel-tous-systèmes).

### Windows 10 et 11

Ouvrez **PowerShell** : menu Démarrer, tapez `PowerShell`, cliquez sur **Windows PowerShell**. Lancez les commandes **une par une** et acceptez les fenêtres d'autorisation qui s'affichent.

#### Étape 1 : outils de compilation C++ de Microsoft

Environ 2 Go à télécharger, comptez 10 à 20 minutes :

```powershell
winget install Microsoft.VisualStudio.2022.BuildTools --override "--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"
```

La première utilisation de `winget` peut demander d'accepter ses conditions : tapez `Y` puis Entrée. Une fenêtre « Visual Studio Installer » s'ouvre et se ferme seule à la fin. Si `winget` n'est pas reconnu, installez **App Installer** depuis le Microsoft Store, puis recommencez.

#### Étape 2 : Rust, Node.js et Git

```powershell
winget install Rustlang.Rustup
winget install OpenJS.NodeJS.LTS
winget install Git.Git
```

**Fermez PowerShell et rouvrez-en un nouveau**, puis :

```powershell
rustup default stable-msvc
```

#### Étape 3 : autoriser npm dans PowerShell

Par défaut, Windows bloque les scripts comme `npm` dans PowerShell (message « l'exécution de scripts est désactivée sur ce système »). Autorisez-les pour votre compte :

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

Répondez `O` (ou `Y`) puis Entrée si une confirmation est demandée.

#### Étape 4 : vérifier

```powershell
rustc --version
node --version
npm --version
git --version
```

Résultat attendu : quatre lignes avec des numéros de version, par exemple `rustc 1.97.0 (…)`, `v24.…` ou plus récent (au moins `v22`), `11.…` et `git version 2.…`.

WebView2, le moteur d'affichage, est déjà présent sous Windows 11 et Windows 10 à jour. S'il manque, la fenêtre du logiciel restera blanche : installez-le alors depuis la [page WebView2 de Microsoft](https://developer.microsoft.com/fr-fr/microsoft-edge/webview2/) (« Evergreen Bootstrapper »).

Pour la connexion à GitHub, rien à préparer : une fenêtre de connexion s'ouvrira automatiquement au premier `git clone`.

Passez maintenant à [Récupérer le code et lancer le logiciel](#récupérer-le-code-et-lancer-le-logiciel-tous-systèmes).

### macOS

Ouvrez le **Terminal** : Finder → Applications → Utilitaires → Terminal (ou Cmd + Espace, tapez `Terminal`).

#### Étape 1 : outils de développement d'Apple

```bash
xcode-select --install
```

Une fenêtre s'ouvre : cliquez sur **Installer** et attendez la fin (5 à 15 minutes). Si le Terminal répond `command line tools are already installed`, ils sont déjà là : passez à l'étape suivante.

#### Étape 2 : Homebrew

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

Le programme demande votre mot de passe de session (rien ne s'affiche pendant la saisie), puis `Press RETURN to continue` : appuyez sur Entrée.

À la fin, sur un Mac à puce Apple (M1, M2, M3…), il affiche une section **Next steps** avec des commandes à lancer. Lancez-les, ou bien celles-ci, qui font la même chose :

```bash
echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> ~/.zprofile
eval "$(/opt/homebrew/bin/brew shellenv)"
```

Vérifiez avec `brew --version` : résultat attendu `Homebrew 4.…` ou plus récent.

#### Étape 3 : Node.js et Git

```bash
brew install node git
```

Vérifiez avec `node --version` : résultat attendu `v22.…` ou plus récent.

#### Étape 4 : Rust

```bash
curl --proto '=https' --tlsv1.2 https://sh.rustup.rs -sSf | sh
```

Au menu qui s'affiche (`1) Proceed with standard installation (default - just press enter)`), appuyez sur **Entrée**. Quand il affiche `Rust is installed now. Great!` :

```bash
. "$HOME/.cargo/env"
rustc --version
```

Résultat attendu : `rustc 1.97.0 (…)` ou plus récent.

#### Étape 5 : connexion à GitHub

```bash
brew install gh
gh auth login
```

Répondez : **GitHub.com**, puis **HTTPS**, puis **Yes**, puis **Login with a web browser**. Notez le code affiché, appuyez sur Entrée, collez-le dans le navigateur et autorisez. Résultat attendu : `✓ Logged in as votre-identifiant`.

### Récupérer le code et lancer le logiciel (tous systèmes)

Dans le terminal (PowerShell sous Windows), placez-vous dans le dossier où vous voulez ranger le code, par exemple votre dossier personnel, puis téléchargez-le :

```bash
cd ~
git clone https://github.com/christianbarthelemy-glitch/atelier-roman.git
cd atelier-roman
```

Résultat attendu : `Cloning into 'atelier-roman'...` puis quelques lignes se terminant par `done.` Un dossier `atelier-roman` est créé dans votre dossier personnel. Sous Windows, une fenêtre de connexion GitHub peut s'ouvrir : choisissez **Sign in with your browser**.

Installez les composants de l'interface (une minute environ, à refaire après chaque mise à jour du code) :

```bash
npm install
```

Résultat attendu : une ligne du type `added 150 packages`. Des lignes `npm warn` peuvent s'afficher : elles sont sans gravité.

Lancez le logiciel :

```bash
npm run tauri dev
```

Le **premier lancement prend 5 à 15 minutes** : de nombreuses lignes `Compiling …` défilent, c'est normal. Les lancements suivants prennent quelques secondes. La fenêtre **Atelier Roman** s'ouvre ensuite.

Pour essayer tout de suite : cliquez sur **Ouvrir un dossier…** et choisissez `atelier-roman/exemples/Le Port des Brumes`.

Pour **quitter**, fermez la fenêtre (ou appuyez sur Ctrl + C dans le terminal).

Pour **relancer** le logiciel un autre jour : ouvrez un terminal, puis

```bash
cd ~/atelier-roman
npm run tauri dev
```

Pour **récupérer les dernières modifications** :

```bash
cd ~/atelier-roman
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
| `npm`, `node`, `nvm`, `rustc` ou `cargo` : « commande introuvable » / `command not found` | Fermez et rouvrez le terminal ; sinon refaites l'étape d'installation de cet outil |
| Windows : « l'exécution de scripts est désactivée sur ce système » | Étape 3 de Windows : `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| `git clone` : `Repository not found` ou demande de mot de passe | La connexion à GitHub n'est pas faite : relancez `gh auth login` (Linux, macOS) |
| `npm install` : `ENOENT … package.json` | Vous n'êtes pas dans le bon dossier : faites `cd ~/atelier-roman` |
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
