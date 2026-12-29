# Graphiarium

Logiciel d'écriture de romans pour **Linux**, **Windows**, **Android** (téléphone et tablette) et **iPad** : manuscrit découpé en chapitres et scènes (ou en livres, chapitres et scènes), fiches entièrement configurables (personnages, lieux…), images au milieu du texte liées à une fiche, dictée vocale sur Android.

![L'éditeur sous Linux](docs/captures/editeur.png)

> **Prototype.** Cette version sert à essayer l'écriture, la dictée, les correcteurs d'orthographe et de grammaire, la chronologie, la notes et idées et la synchronisation **Nextcloud**. La synchronisation Google Drive viendra ensuite.

## Sommaire

1. [Installer la version de test sur Android](#1-installer-la-version-de-test-sur-android)
2. [Installer la version de test sur Ubuntu](#2-installer-la-version-de-test-sur-ubuntu)
3. [Installer la version de test sur Windows](#3-installer-la-version-de-test-sur-windows)
4. [Installer la version de test sur iPad](#4-installer-la-version-de-test-sur-ipad)
5. [Premiers pas](#5-premiers-pas) (dont [la synchronisation Nextcloud](#synchroniser-avec-nextcloud))
6. [Préparer un ordinateur Ubuntu pour développer](#6-préparer-un-ordinateur-ubuntu-pour-développer)
7. [Format des romans et architecture](#7-format-des-romans-et-architecture)
8. [En cas de problème](#8-en-cas-de-problème)

Les versions prêtes à installer se trouvent dans la page **[Releases](https://github.com/christianbarthelemy-glitch/atelier-roman/releases)** du dépôt. Le dépôt est public : aucun compte GitHub n'est nécessaire pour les télécharger.

---

## 1. Installer la version de test sur Android

Testé pour Google Pixel 10 et Samsung Galaxy Tab S8 (et tout appareil Android 64 bits récent).

**Étape 1 : télécharger l'application.**

1. Sur le téléphone ou la tablette, ouvrez **Chrome**.
2. Ouvrez la page [Releases](https://github.com/christianbarthelemy-glitch/atelier-roman/releases) du dépôt.
3. Dans la version la plus récente, section **Assets**, touchez **`graphiarium-android.apk`**. Chrome peut avertir que « ce type de fichier peut être dangereux » : touchez **Télécharger quand même**.

**Étape 2 : l'installer.**

1. À la fin du téléchargement, touchez **Ouvrir** (ou ouvrez l'application **Fichiers** → **Téléchargements** → `graphiarium-android.apk`).
2. Android indique que Chrome n'est pas autorisé à installer des applications : touchez **Paramètres**, activez **Autoriser cette source**, puis revenez en arrière.
3. Touchez **Installer**.
4. Si **Play Protect** affiche « Application non vérifiée » : touchez **Plus de détails** → **Installer quand même**. C'est normal pour une application qui ne vient pas du Play Store.

Vérification : l'icône **Graphiarium** apparaît parmi vos applications.

**Étape 3 : préparer la dictée hors ligne (recommandé).**

La dictée utilise la reconnaissance vocale de votre appareil. Pour qu'elle fonctionne sans connexion, installez le français :

- **Pixel 10** : **Paramètres** → **Système** → **Langues** → **Reconnaissance vocale sur l'appareil** → ajoutez **Français (France)**.
- **Galaxy Tab S8** : la reconnaissance passe par les services vocaux de Google. Dans **Paramètres** → **Gestion globale** → **Liste et paramètres du clavier**, vérifiez que la **Saisie vocale Google** est présente ; dans ses paramètres, ouvrez **Reconnaissance vocale hors connexion** et téléchargez **Français**.

Les intitulés exacts peuvent varier selon la version d'Android.

**Mettre à jour plus tard :** téléchargez le nouvel `graphiarium-android.apk` et installez-le par-dessus. Vos romans sont conservés. Si Android refuse (« conflit avec un package existant »), ne désinstallez pas sans lire la remarque ci-dessous.

> **Important :** au premier lancement, choisissez de ranger vos romans dans **Documents/Graphiarium** (Android demande alors d'autoriser « Accès à tous les fichiers » : activez-le, puis revenez à Graphiarium). Ils restent ainsi sur l'appareil si vous désinstallez l'application. Si vous les laissez **dans l'application**, la désinstaller les efface (ainsi que les modèles d'IA téléchargés) : synchronisez-les avec Nextcloud, ou exportez-les, avant de désinstaller.
>
> **Ancien nom :** jusqu'à la version 0.14, l'application s'appelait « Atelier Roman ». La nouvelle version s'installe par-dessus et garde vos romans.

## 2. Installer la version de test sur Ubuntu

Fonctionne sur Ubuntu 22.04 et plus récent, ainsi que Debian 12, Linux Mint 21 et plus récents.

1. Dans votre navigateur, ouvrez la page [Releases](https://github.com/christianbarthelemy-glitch/atelier-roman/releases) et téléchargez **`graphiarium_…_amd64.deb`**. Il arrive dans votre dossier **Téléchargements**.
2. Ouvrez un terminal (**Ctrl + Alt + T**) et tapez :

   ```bash
   cd ~/Téléchargements
   sudo apt install ./graphiarium_*_amd64.deb
   ```

   `sudo` demande votre mot de passe de session : rien ne s'affiche pendant la saisie, c'est normal. Tapez-le puis **Entrée**.

3. Vérifiez :

   ```bash
   dpkg -s graphiarium | grep -E 'Status|Version'
   ```

   Résultat attendu :

   ```
   Status: install ok installed
   Version: 0.42.1
   ```

4. Lancez **Graphiarium** depuis le menu des applications (touche **Super**, tapez « Graphiarium »), ou dans le terminal :

   ```bash
   graphiarium
   ```

**Mettre à jour plus tard :** téléchargez le nouveau `.deb` et refaites l'étape 2 (apt remplace l'ancienne version, vos romans ne sont pas touchés). **Désinstaller :** d'abord, si vous ne comptez pas réinstaller, **Réglages → Sauvegarde → Données de l'application → Tout supprimer avant de désinstaller** (modèles d'IA, dictée, réglages, corbeille : plusieurs Go possibles), puis `sudo apt remove graphiarium`. Vos romans, dans `~/Documents/Romans`, ne sont pas touchés.

**Ancien nom :** jusqu'à la version 0.14, le logiciel s'appelait « Graphiarium » (paquet `atelier-roman`). Le paquet `graphiarium` le remplace automatiquement à l'installation ; vos réglages, modèles d'IA et romans sont gardés.

Autres distributions : téléchargez `graphiarium-…-linux-x64.tar.gz`, décompressez-le, puis lancez `bundle/graphiarium`. Il faut la bibliothèque GTK 3 (presque toujours déjà installée).

## 3. Installer la version de test sur Windows

1. Ouvrez la page des [versions publiées](https://github.com/christianbarthelemy-glitch/atelier-roman/releases), et dans la plus récente, section **Assets**, téléchargez **`graphiarium-windows-x64.zip`**.
2. Clic droit sur le fichier téléchargé (dossier **Téléchargements**) → **Extraire tout…** → **Extraire**. Vous pouvez ensuite déplacer le dossier extrait où vous voulez (par exemple dans `Documents`).
3. Dans le dossier extrait, double-cliquez sur **`graphiarium.exe`**.
4. Si Windows affiche « Windows a protégé votre ordinateur » : cliquez sur **Informations complémentaires** → **Exécuter quand même** (le logiciel n'est pas signé par un éditeur payant ; ce message n'apparaît qu'une fois).
5. Pour le retrouver facilement : clic droit sur **`graphiarium.exe`** → **Afficher d'autres options** → **Envoyer vers** → **Bureau (créer un raccourci)**.
6. Mise à jour : téléchargez le nouveau .zip, extrayez-le à la place de l'ancien dossier. Vos romans ne sont pas dans ce dossier : ils ne bougent pas.

Vos romans sont rangés dans **Documents\Romans**.

## 4. Installer la version de test sur iPad

Le fichier iPad est joint aux versions publiées après la 0.42.1. Il n'est pas signé : Apple oblige à le signer avec un compte Apple avant de l'installer. Le logiciel libre [iloader](https://github.com/nab138/iloader) s'en charge depuis un ordinateur, ici sous Ubuntu.

**Quel compte Apple ?** Avec un compte gratuit, la signature dure 7 jours et Apple refuse parfois la connexion ou l'enregistrement de l'iPad. Avec un compte développeur payant (99 $ par an), elle dure normalement un an.

1. Ouvrez la page [Releases](https://github.com/christianbarthelemy-glitch/atelier-roman/releases), et dans la version la plus récente, section **Assets**, téléchargez **`graphiarium-ipad-non-signe.ipa`**.
2. Installez iloader (la première fois seulement). Dans un terminal (**Ctrl + Alt + T**) :

   ```bash
   cd ~/Téléchargements
   wget https://github.com/nab138/iloader/releases/latest/download/iloader-linux-amd64.deb
   sudo apt update
   sudo apt install usbmuxd ./iloader-linux-amd64.deb
   dpkg -s iloader | grep Version
   ```

   Résultat attendu : `Version: 2.4.8` ou plus récent. Prenez iloader uniquement à cette adresse : d'autres sites portent le même nom.
3. Déverrouillez l'iPad, branchez-le en USB, touchez **Se fier** et entrez votre code.
4. Lancez **iloader**, connectez-vous avec votre compte Apple, sélectionnez l'iPad, cliquez sur **Importer IPA** et choisissez le fichier téléchargé. Gardez l'iPad déverrouillé jusqu'au message de réussite.
5. Sur l'iPad, la première fois :
   - si **Réglages** → **Général** → **VPN et gestion de l'appareil** affiche votre compte Apple, touchez-le, puis **Faire confiance** ;
   - dans **Réglages** → **Confidentialité et sécurité**, tout en bas, activez **Mode développeur**. L'iPad redémarre ; confirmez ensuite l'activation.
6. Ouvrez **Graphiarium** : l'écran « Bienvenue dans Graphiarium » apparaît.

**Mettre à jour, ou renouveler la signature :** refaites les étapes 1, 3 et 4 avec le même compte Apple, **sans supprimer Graphiarium de l'iPad**. Supprimer l'application efface les romans qu'elle contient : configurez d'abord [la synchronisation Nextcloud](#synchroniser-avec-nextcloud).

## 5. Premiers pas

- **Roman d'exemple** : sur l'écran d'accueil, touchez **Roman d'exemple** pour ouvrir « Le Port des Brumes », avec un personnage, un lieu et une image liée.
- **Nouveau roman** : donnez-lui un titre ; un premier chapitre et une première scène sont créés.
- **Gérer ses romans** : sur l'écran d'accueil, le bouton ⋮ d'un roman permet de le renommer, le dupliquer, le déplacer, ouvrir son dossier ou le mettre à la corbeille (restaurable en bas de l'écran d'accueil).
- **Onglets des fiches** : Réglages → **Modèles de fiches** → **Ajouter un onglet**, puis choisissez l'onglet de chaque champ.
- **Structure du manuscrit** : Chapitre > Scène par défaut, avec autant de niveaux au-dessus que vous voulez, nommés par vous (Livre, Tome > Partie, Acte…). Créez vos structures et choisissez celle par défaut dans Réglages → Écriture → **Structure du manuscrit** ; pour un seul roman, bouton ⋮ à droite de « Manuscrit ». Boutons **+** dans le panneau de gauche pour créer regroupements, chapitres et scènes ; chaque élément se plie et se déplie. **Glissez-déposez** une scène, un chapitre ou un regroupement pour le déplacer (appui long sur tablette et téléphone) ; le bouton ⋮ permet de renommer ou de supprimer. Sur téléphone, le panneau s'ouvre avec le bouton ☰ en haut à gauche.

  ![Un roman découpé en livres](assets/captures/livres.png)
- **Raccourcis clavier** : les raccourcis habituels (Ctrl+S, Ctrl+Z, Ctrl+Y, Ctrl+B/I/U, Ctrl+L/E/R/J pour les alignements, Ctrl+F, Ctrl+H, F11…) ; la liste complète est dans le guide (menu Aide).
- **Univers** (panneau de gauche, sous le manuscrit) : les fiches rangées par type (Personnages, Lieux…), chaque type fermé par défaut ; touchez-le pour l'ouvrir. Touchez **UNIVERS** pour voir toutes les fiches en **cartes** (filtre par type, recherche). Ce qu'affichent les cartes se règle dans Réglages → **Univers**.
- **Mode concentration** : bouton plein écran à gauche du titre du chapitre : seule la page reste, en plus grand. **Échap** pour en sortir.
- **Aperçu du livre** : en bas du panneau de gauche : le roman mis en pages au format choisi (poche, roman, A5, grand format, A4), avec le nombre de pages. Chaque chapitre commence sur une nouvelle page.
- **Fiches** : boutons **+** à côté de « Personnages » ou « Lieux » (section Univers). Les champs proposés viennent du modèle de la fiche (voir [section 7](#7-format-des-romans-et-architecture)).
- **Image d'une fiche dans le texte** : bouton 🖼️ de la barre d'outils, puis choisissez la fiche. Si elle n'a pas encore d'image, choisissez-en une : elle est aussi ajoutée à la fiche. Touchez le nom sous l'image pour ouvrir la fiche.
- **Dictée** : touchez le **micro** (au bout de la barre d'outils), autorisez l'accès au micro la première fois, puis parlez. Le texte s'insère à l'endroit du curseur. La dictée continue après chaque pause ; touchez à nouveau le micro pour l'arrêter. Vous pouvez dicter la ponctuation : « virgule », « point » (en fin de phrase), « point d'interrogation », « point d'exclamation », « deux points », « point virgule », « points de suspension », « ouvrez les guillemets », « fermez les guillemets », « à la ligne ». Deux moteurs (Réglages → Écriture → Dictée) :
  - **Reconnaissance du système** (Android seulement) : celle de Google, rapide, le texte s'affiche pendant que vous parlez ;
  - **Hors ligne (Whisper)** : tout se passe sur l'appareil, **sans Internet**, sur Android, Ubuntu et Windows (sur ordinateur, c'est le seul moteur). Téléchargez d'abord le modèle une fois dans Réglages → Écriture → Dictée → **Télécharger** : « Whisper small » (recommandé, 640 Mo à télécharger, 360 Mo installé) ou « Whisper base » (plus léger, moins précis). Wi-Fi conseillé. Le texte arrive phrase par phrase, une à deux secondes après chaque pause ; au-dessus de la page, « Écoute… » puis « Transcription… » indiquent où en est la dictée.
- **Description et objectifs du chapitre** : au-dessus du texte, deux cadres « Description du chapitre » et « Objectifs du récit ». Le petit bouton ⌃ à droite du titre du chapitre les masque ou les affiche.
- **Barre d'outils** : annuler/rétablir, gras, italique, souligné, barré, alignements (gauche, centré, droite, justifié), style du paragraphe (Normal, Titre 1 à 3, Citation), listes numérotées et à puces, séparateur de scène ⁂, surligneur, effacer la mise en forme, image d'une fiche, **Aa** (police et taille), **rechercher et remplacer** (Ctrl+F / Ctrl+H : occurrences surlignées en jaune, celle en cours en orange, Remplacer ou Tout remplacer), puis le micro.
- **Correcteur orthographique** : les mots inconnus sont soulignés en rouge ondulé. **Clic droit** sur un mot souligné : choisissez une proposition de remplacement, ou **Ajouter au dictionnaire**. Les noms de vos fiches (personnages, lieux…) sont acceptés automatiquement. Désactivable dans Réglages → Écriture, où le bouton « Ouvrir la liste » montre votre dictionnaire personnel (mot, définition facultative, case Corbeille). Ce dictionnaire est rangé avec vos romans et donc synchronisé entre vos appareils.
- **Correcteur de grammaire** ([Grammalecte](https://grammalecte.net), intégré, sans Internet) : accords, conjugaisons, participes passés, homophones (a/à, ces/ses…), ponctuation. Les fautes sont soulignées en **bleu** ondulé. **Clic droit** sur une faute : l'explication, les corrections proposées (cliquez pour remplacer) et **Ignorer**. Réglages → Écriture : désactiver la grammaire, ou vérifier aussi la typographie fine (apostrophe typographique ’, espaces insécables avant ; : ! ?), désactivée par défaut.
- **Assistant IA** (sur l'appareil sans Internet, ou en ligne au choix) : Réglages → **Assistant IA**. *Sur cet appareil* : téléchargez un modèle (Gemma 4 conseillé, en trois tailles selon la mémoire de l'appareil), en chercher un autre sur Hugging Face (avec vérification de la mémoire nécessaire) ou importer un fichier `.gguf` ; l'avancement du téléchargement s'affiche avec le pourcentage et le temps restant, et « Modèles sur le disque » permet de supprimer les fichiers. *En ligne* : choisissez le service (Mistral, Claude, ChatGPT, Gemini, OpenRouter, Ollama…), collez votre clé d'accès, choisissez le modèle dans la liste, puis **Tester** ; le texte traité est alors envoyé à ce service. Ensuite : boutons **Synonymes** (mot ou expression sélectionné), **Reformuler**, **Corriger**, **Développer** sous le texte de l'éditeur ; **Assistant IA** en bas du panneau de gauche pour les résumés de chapitres, les moments clés et l'audit de cohérence ; **+** d'un chapitre → **Importer depuis une image** pour recopier un manuscrit photographié. Détails dans le guide (menu Aide).
- **Exporter le livre** (en bas du panneau de gauche) : tout le manuscrit en un seul fichier **PDF** (mis en pages au format du livre, prêt à imprimer), **Word (DOCX)**, **LibreOffice (ODT)**, **ePub** (liseuse) ou **Markdown**. Indiquez le nom d'auteur pour la page de titre ; la mise en pages vient de Réglages → Écriture. Sur Android, le fichier va dans le dossier `exports` du roman.
- **Analyse** (en bas du panneau de gauche) : nombre de mots ou de signes par chapitre ou par scène, moyenne, chapitre le plus long, part des dialogues, et répartition estimée entre dialogues, action, narration et description (expliquée en bas de l'écran). Touchez une ligne pour le détail, ✎ pour l'ouvrir dans l'éditeur.
- **Analyse → Style** (sans IA) : répétitions proches, tics de langage (et votre propre liste), débuts de phrases répétitifs, verbes ternes, phrases très longues, dialogues sans incise ; les répétitions et vos tics peuvent être surlignés dans l'éditeur tant que l'analyse est active.
- **Analyse → Relecture par l'IA** : structure et objectifs, personnages et voix, rythme, univers et cohérence, analyse complète, fils narratifs ; chapitre par chapitre, ou tout le roman si le modèle a assez de mémoire. Chaque remarque mène au passage, se coche une fois traitée, part dans Notes et idées ; les analyses sont conservées et datées (onglet Historique), et peuvent toutes être supprimées.
- **IA et fiches** : en haut d'une fiche, **Générer / compléter** remplit les champs d'après votre description et le manuscrit (vous cochez ce que vous gardez) ; **Q&A** (personnages) permet de poser des questions au personnage, qui répond d'après sa fiche et le roman, et les échanges ne sont enregistrés dans la fiche que si vous le choisissez ; **Autre époque…** copie la fiche pour décrire le personnage à un autre moment du roman (image et champs propres, fiches reliées).
- **Notes et idées** (en bas du panneau de gauche) : tapez une idée dans le cadre du haut puis **Noter** (ou **Ctrl + Entrée**) ; sur Android, le micro permet de la dicter. Un mot précédé de `#` devient une étiquette (`#intrigue`, `#alice`) : touchez une étiquette pour ne voir que ces idées, ou cherchez dans le champ **Rechercher**. Touchez une idée pour lui donner un titre, la compléter, la supprimer, ou **Créer la scène** : une scène est ajoutée à la fin du chapitre choisi, avec le texte de l'idée, et l'idée quitte la boîte.
- **Relations entre fiches** : tout en haut d'une fiche, cadre **Relations** → **Ajouter une relation** : la nature du lien en texte libre (« sœur de », « habite à », « rival de »… des propositions s'affichent en tapant), la fiche concernée, et une précision facultative. La relation apparaît aussi dans l'autre fiche, avec son **inverse** s'il est connu (Alice « parent de » Jean → Jean est « enfant de » Alice). La liste des types de relations et de leurs inverses se modifie dans Réglages → **Types de relations** (pour l'application, ou propre à un roman). Pour une **vue d'ensemble**, touchez **Relations** en bas du panneau de gauche : un schéma relie les fiches par des flèches (choisissez une fiche en haut pour la mettre au centre), avec la liste de toutes les relations à côté ; **Nouvelle relation** permet d'en ajouter une directement. Touchez un nom pour ouvrir sa fiche.
- **Chronologie** (en bas du panneau de gauche) : la frise de l'histoire, dans l'ordre des dates. Elle réunit :
  - les **événements** que vous créez avec **Nouvel événement** (titre, date, date de fin facultative, personnages et lieux concernés, ce qui se passe). Touchez un événement pour le modifier ou le supprimer ;
  - les **scènes datées** : sous le titre d'une scène, touchez **Dater dans l'histoire**. Le bouton 👤+ à côté lie la scène à des personnages ou des lieux ;
  - les **dates des fiches** : tout champ de type « Date » d'une fiche (par exemple « Naissance » d'un personnage).

  Les dates sont du **texte libre** : `1892-03-14`, `14/03/1892 08h30`, `Jour 3`, `An 12` ou `-52` (avant l'an 1) sont rangés correctement. Le bouton 📅 propose aussi un calendrier. En haut de la frise, filtrez par **personnage ou lieu** et par sorte d'élément. Touchez une scène ou une fiche pour l'ouvrir.
- **Synchronisation** avec Nextcloud ou tout cloud WebDAV (pCloud, Koofr, kDrive…) : voir [ci-dessous](#synchroniser-avec-nextcloud) ; pour un autre cloud WebDAV, choisissez « Autre cloud WebDAV » et donnez l’adresse WebDAV du service.
- **Aide** : bouton **?** en bas du panneau de gauche (ou en bas à gauche de l'accueil). Onglet **Guide utilisateur** : le mode d'emploi complet du logiciel ; onglet **À propos** : le **numéro de version** installé et les composants utilisés.
- **Téléphone et tablette** : quand l'écran est étroit, la barre d'outils de l'éditeur **défile** horizontalement (faites-la glisser du doigt).
- **Réglages** : bouton ⚙ **Réglages** en bas du panneau de gauche (ou en bas à gauche de l'accueil) :
  - **Apparence** : thème clair, sombre ou celui du système ; couleur du fond et de la page ; taille de l'interface.
  - **Écriture** : format et typographie : police ; taille et interligne séparés pour l'éditeur, le mode concentration et l'aperçu ; alignement du texte imprimé (fidèle à l'éditeur, justifié, à gauche) ; alinéa de première ligne ; format cible du livre. Puis correcteurs d'orthographe et de grammaire ; dictée (moteur, téléchargement des modèles Whisper).
  - **Univers** : éléments affichés sur les cartes (nom, type, image, rôle, âge ou date de naissance, nombre de relations, nombre de scènes) et taille des cartes.
  - **Sauvegarde** : dossier où sont rangés les romans (choisissez par exemple un dossier synchronisé Nextcloud) ; sauvegarde automatique oui/non et fréquence (dès une pause de frappe, ou toutes les 1, 2, 5, 10, 15 ou 30 minutes). Sans sauvegarde automatique, enregistrez avec **Ctrl + S** ou le bouton **Enregistrer** ; le texte est quand même enregistré quand vous changez de scène, pour ne rien perdre.
  - **Modèles de fiches** : voir ci-dessous.
  - **Types de relations** : nom et inverse de chaque relation proposée ; **Application** ou **Ce roman** (fichier `relations.json` du dossier `_modeles` ou `modeles/` du roman).
- **Modèles de fiches** (Réglages → Modèles de fiches) : chaque type de fiche (Personnages, Lieux…) a une liste de champs. Pour chaque champ : son **nom**, une **explication** affichée sous le champ, et son **type** : texte court, texte long, nombre, date, case à cocher, liste de choix (un choix par ligne), image, lien vers une autre fiche. Glissez la poignée ≡ pour changer l'ordre ; **Nouveau type de fiche** pour créer par exemple « Objets » ou « Époques ».
  - **Application** : modèles communs à tous vos romans (dossier `_modeles` à côté de vos romans).
  - **Ce roman** (quand un roman est ouvert) : enregistrer un modèle ici crée une version propre à ce roman, dans son dossier `modeles/`, qui remplace celle de l'application pour ce roman seulement. **Revenir au modèle de l'application** l'efface.

> Si vous aviez installé le roman d'exemple avec la version 0.2.0, ses modèles sont considérés comme « propres au roman ». Pour qu'il utilise ceux de l'application : Réglages → Modèles de fiches → Ce roman → choisissez le modèle → **Revenir au modèle de l'application**.

### Synchroniser avec Nextcloud

La synchronisation copie vos romans (et vos modèles de fiches) dans un dossier de votre Nextcloud, et récupère ce que vous avez écrit sur un autre appareil. Elle se fait toute seule à l'ouverture du logiciel, quand vous revenez à la liste des romans et quand vous fermez les réglages ; le bouton **Synchroniser** (accueil, ou en bas du panneau d'un roman) la lance à la demande.

**Étape 1 : créer un mot de passe d'application dans Nextcloud.** Il sert uniquement à Graphiarium et peut être révoqué sans changer votre mot de passe habituel.

1. Ouvrez votre Nextcloud dans le navigateur et connectez-vous.
2. Cliquez sur votre **avatar** (en haut à droite) → **Paramètres personnels** → **Sécurité** (colonne de gauche).
3. Tout en bas, section **Appareils & sessions** : tapez `Graphiarium` dans le champ « Nom de l'application », puis cliquez sur **Créer un nouveau mot de passe d'application**.
4. Nextcloud affiche un **identifiant** et un **mot de passe** (de la forme `xxxxx-xxxxx-xxxxx-xxxxx-xxxxx`). Copiez-les : le mot de passe ne sera plus affiché.

**Étape 2 : régler Graphiarium.** ⚙ **Réglages** → onglet **Sauvegarde** → section **Nextcloud** :

1. Activez **Synchroniser mes romans avec Nextcloud**.
2. **Adresse du serveur** : celle que vous tapez dans le navigateur, par exemple `https://cloud.exemple.fr`.
3. **Identifiant Nextcloud** et **Mot de passe d'application** : ceux de l'étape 1.
4. **Dossier sur Nextcloud** : `Graphiarium` par défaut ; il est créé s'il n'existe pas.
5. Touchez **Tester la connexion**. Résultat attendu : « Connexion réussie. Le dossier « Graphiarium » est prêt (vide pour l'instant). » la première fois.
6. Fermez les réglages : la première synchronisation envoie vos romans. La ligne « Nextcloud : … » de l'accueil indique ce qui a été envoyé et reçu, et l'heure.

Faites la même chose sur chaque appareil (avec le même dossier) : les romans s'y retrouvent.

**Bon à savoir**

- **Rien n'est jamais écrasé.** Si le même fichier a été modifié sur deux appareils entre deux synchronisations, les deux versions sont gardées : la plus récente garde son nom, l'autre devient une copie `… (conflit 2026-12-15 16h27)`. Sur un appareil qui se synchronise pour la première fois, c'est la version du cloud qui garde le nom (un roman d'exemple ou des modèles recréés sur une nouvelle tablette ne remplacent donc pas votre travail). Pour choisir la version à garder, cliquez sur **Conflits à régler** dans le panneau de gauche : les deux versions s'affichent côte à côte, différences surlignées, avec un bouton **Garder cette version** sous chacune. La version écartée est rangée dans le dossier de l'application (`versions-ecartees`).
- **Suppressions** : un fichier supprimé sur un appareil est supprimé sur les autres, sauf s'il y a été modifié entre-temps (il est alors gardé).
- **Sécurité** : si le dossier Nextcloud apparaît vide alors que des romans y avaient déjà été envoyés (mauvais dossier, serveur en panne), la synchronisation s'arrête sans rien supprimer.
- **Mot de passe** : il est enregistré sur l'appareil, dans un fichier lisible par vous seul (`~/.local/share/com.atelierroman.atelier_roman/compte-nextcloud.json` sous Ubuntu), pas dans le trousseau du système. C'est pour cela qu'il faut un mot de passe d'application, que vous pouvez révoquer dans Nextcloud (même écran qu'à l'étape 1).
- **Ne combinez pas** avec le client de bureau Nextcloud sur le même dossier : si votre dossier des romans est déjà synchronisé par le client Nextcloud, laissez la synchronisation d'Graphiarium désactivée sur cet ordinateur.

## 6. Préparer un ordinateur Ubuntu pour développer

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

Résultat attendu : `Cloning into 'atelier-roman'...` puis, après `flutter run`, de nombreuses lignes. **Le premier lancement prend 5 à 10 minutes** : Flutter télécharge ses composants et compile le cœur Rust. La fenêtre **Graphiarium** s'ouvre ensuite. Pour quitter, fermez la fenêtre ou tapez `q` dans le terminal.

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

Les versions sont construites et publiées automatiquement par GitHub (Linux, Android, Windows et iPad) à chaque envoi sur la branche `main`, si le numéro de version a changé. Les autres envois ne construisent que Linux ; Actions → Construction → Run workflow construit aussi Android, Windows et iPad à la demande. Pour publier, augmentez la version dans `pubspec.yaml`, par exemple `version: 0.2.0+2` → `version: 0.2.1+3` (le nombre après `+` doit toujours augmenter, Android en a besoin), puis envoyez le changement sur `main`.

La nouvelle version apparaît ensuite dans **Releases**, une fois toutes les constructions terminées. Si le fichier Windows ou iPad manque (GitHub n'a pas toujours un Mac libre), ouvrez le lancement dans **Actions** et choisissez **Re-run failed jobs** : le fichier est construit, puis ajouté à la version.

## 7. Format des romans et architecture

Un roman est un dossier de fichiers texte, lisibles sans le logiciel :

```
MonRoman/
  projet.json                      titre, langue, version du format
  manuscrit/
    01-larrivee/
      _chapitre.md                 titre, description et objectifs du chapitre
      001-le-quai.md               une scène : en-tête YAML + texte Markdown
    (découpage en livres : manuscrit/01-livre-i/_livre.md + 01-larrivee/…)
  fiches/personnages/alice.md      en-tête YAML = champs de la fiche (et relations), corps = notes
  idees/le-phare.md                une idée : titre, etiquettes, cree + texte
  modeles/personnages.schema.json  (facultatif) modèle propre à ce roman
  chronologie/la-lettre.md         un événement : titre, date, fin, fiches liées + texte
  medias/alice.png
```

Les relations d'une fiche sont dans son en-tête :

```yaml
relations:
- fiche: fiches/personnages/jean-kerbrat.md
  type: frère de
  note: ils ne se parlent plus
```

La date d'une scène et ses fiches liées sont dans son en-tête :

```yaml
date: 1892-03-14 07h00
fiches:
- fiches/personnages/alice.md
- fiches/lieux/le-port.md
```

La synchronisation garde son état dans `.synchro/etat.json` à côté des romans (ce dossier n'est pas envoyé). Les fichiers dont le nom commence par un point ne sont jamais synchronisés.

Une image liée à une fiche s'écrit ainsi dans le texte :

```markdown
![Alice sur le quai](medias/alice.png){fiche=fiches/personnages/alice.md}
```

Les modèles de fiches de l'application sont dans le dossier `_modeles`, à côté des romans (`~/Documents/Romans/_modeles` par défaut). Ce sont de petits fichiers JSON, modifiables dans **Réglages → Modèles de fiches** ou à la main.

Mises en forme enregistrées dans le Markdown : `**gras**`, `*italique*`, `<u>souligné</u>`, `~~barré~~`, `==surligné==`, `## Titre`, `> citation`, `- puce`, `1. numéro`, `---` (séparateur), et l'alignement en fin de paragraphe : `{align=center}`, `{align=right}`, `{align=justify}`. Ces marques ne comptent pas dans le nombre de mots.

| Dossier | Rôle |
| --- | --- |
| `noyau/` | Cœur en Rust : format des romans, écritures sûres (jamais de fichier à moitié écrit), fiches, médias, chronologie, synchronisation (`synchro.rs`) et client Nextcloud/WebDAV (`webdav.rs`). Testé seul. |
| `rust/` | Pont entre le cœur Rust et l'interface ([flutter_rust_bridge](https://cjycode.com/flutter_rust_bridge/)). |
| `lib/` | Interface Flutter : écrans, éditeur [flutter_quill](https://pub.dev/packages/flutter_quill), dictée, conversion Markdown. |
| `outils/paquet-deb.sh` | Fabrication du paquet `.deb`. |
| `rust/grammalecte/`, `outils/grammalecte.sh` | Correcteur de grammaire Grammalecte (version JavaScript compilée), exécuté par le moteur QuickJS intégré au cœur Rust. Le script le met à jour. |
| `.github/workflows/construction.yml` | Tests, constructions Linux/Windows/Android/iPad et publication des versions. |
| `ios/`, `.github/workflows/ipad.yml`, `ipad-fichier.yml` | Projet iPad, compilé sur un Mac de GitHub et essayé dans un iPad simulé. Le fichier est joint à chaque version publiée ; pour l'obtenir entre deux versions : Actions → iPad → Run workflow, puis `ipad-non-signe` en bas de la page du lancement. |

Après une modification de `rust/src/api/`, régénérez le pont : `cargo install flutter_rust_bridge_codegen` (une fois), puis `flutter_rust_bridge_codegen generate`.

Le correcteur utilise le dictionnaire français de Grammalecte (licence MPL 2.0, fichiers dans `rust/dictionnaires/`) et la bibliothèque [spellbook](https://crates.io/crates/spellbook), entièrement en Rust : rien à installer. Le correcteur de grammaire est [Grammalecte](https://grammalecte.net) 2.3.0 (Olivier R., **licence GPL v3**, fichiers dans `rust/grammalecte/`), exécuté par [rquickjs](https://crates.io/crates/rquickjs). Comme il est intégré à l'application, Graphiarium est diffusé sous la même licence, la GPL v3. L'icône de l'application est `assets/icone.png` (les icônes Android et Windows en sont tirées).

**À venir :** synchronisation Google Drive, dictée hors ligne Whisper, export DOCX/EPUB/PDF.

## 8. En cas de problème

| Symptôme | Solution |
| --- | --- |
| Android : « Application non installée » | Libérez de la place, puis réessayez. Si une ancienne version est installée et que le message parle de conflit, signalez-le avant de désinstaller (vos romans seraient effacés). |
| Android : la dictée ne démarre pas | Autorisez le micro : **Paramètres** → **Applications** → **Graphiarium** → **Autorisations** → **Micro**. |
| Ubuntu : « Micro inaccessible » en lançant la dictée | Installez l'outil d'enregistrement : `sudo apt install pulseaudio-utils` (déjà présent sur la plupart des Ubuntu ; le paquet `.deb` l'installe aussi). Vérifiez aussi que le micro est choisi dans **Paramètres** → **Son** → **Entrée**. |
| Ubuntu : la lecture à voix haute ne démarre pas | Installez `espeak-ng` (conversion du texte en sons) : `sudo apt install espeak-ng` (le paquet `.deb` l'installe aussi). |
| Dictée hors ligne : « Le modèle … n'est pas installé » | Réglages → Écriture → Dictée → **Télécharger** (une seule fois). |
| Dictée hors ligne : le téléchargement échoue | Vérifiez la connexion et la place libre (1 Go conseillé), puis recommencez : un téléchargement interrompu ne laisse rien de cassé. |
| Android : « Réseau indisponible » pendant la dictée | Installez le français hors ligne ([section 1, étape 3](#1-installer-la-version-de-test-sur-android)). |
| Ubuntu : `apt` répond `Unable to locate package` | Vérifiez que vous êtes dans le dossier **Téléchargements** et que le nom commence par `./`. |
| `rustc`, `flutter` ou `gh` : `command not found` | Fermez et rouvrez le terminal ; sinon refaites l'étape d'installation de cet outil. |
| `git clone` : `Repository not found` | La connexion à GitHub n'est pas faite : relancez `gh auth login`. |
| `flutter run` semble bloqué sur « Building » | C'est normal la première fois : comptez 5 à 10 minutes. |
| Ubuntu : à la fin de `apt install`, « Notification : … n'est pas accessible par l'utilisateur « _apt » » | Ce n'est pas une erreur : apt a simplement lu le fichier en tant qu'administrateur. L'installation a réussi. |
| Nextcloud : « identifiant ou mot de passe refusé par le serveur » | Recréez un mot de passe d'application ([étape 1](#synchroniser-avec-nextcloud)) et recopiez-le sans espace. L'identifiant est celui affiché par Nextcloud avec le mot de passe. |
| Nextcloud : erreur de connexion ou d'adresse | Vérifiez l'adresse dans le navigateur ; elle doit commencer par `https://`. Sans réseau, la synchronisation échoue sans rien changer : relancez-la plus tard. |
| Une scène « (conflit …) » est apparue | Le même texte a été modifié sur deux appareils : les deux versions sont gardées. Cliquez sur **Conflits à régler** dans le panneau de gauche pour comparer et choisir. Voir « Bon à savoir » dans [Synchroniser avec Nextcloud](#synchroniser-avec-nextcloud). |
| La même image est présente plusieurs fois dans `medias` | Versions antérieures à la 0.14.0 : chaque choix d'image en faisait une copie. Menu **⋮** du roman → **Retirer les images inutilisées…**. |
| Une police choisie dans les réglages ne change rien | Elle n'est pas installée sur cet appareil : choisissez-en une autre (sous Ubuntu, `fc-list : family \| sort -u` liste les polices installées). |

## Licence

Graphiarium est un logiciel libre, distribué sous la licence publique générale GNU version 3 (GPL v3) : voir le fichier [LICENSE](LICENSE). Vous pouvez l'utiliser, l'étudier, le modifier et le redistribuer, à condition de redistribuer aussi le code source sous la même licence. Le dictionnaire français (MPL 2.0) et la police PT Serif (SIL Open Font License) gardent leurs propres licences.
