# Guide d'Atelier Roman

Atelier Roman sert à écrire un roman découpé en **chapitres** et en **scènes**, avec des **fiches** (personnages, lieux…), une **chronologie**, une **boîte à idées**, des correcteurs d'orthographe et de grammaire, et la dictée vocale.

Vos romans sont de simples fichiers texte, rangés dans un dossier de votre appareil (par défaut `Documents/Romans`). Ils restent lisibles sans le logiciel.

## Pour commencer

- **Roman d'exemple** : sur l'écran d'accueil, touchez **Roman d'exemple** pour ouvrir « Le Port des Brumes ». Il contient un personnage, un lieu, une image liée et une petite chronologie : idéal pour essayer.
- **Nouveau roman** : touchez **Nouveau roman** et donnez-lui un titre. Un premier chapitre et une première scène sont créés.
- **Ouvrir un dossier…** : ouvre un roman rangé ailleurs.

Dans un roman, le **panneau de gauche** liste les chapitres, les scènes et les fiches. Sur téléphone, il s'ouvre avec le bouton ☰ en haut à gauche. En bas du panneau : Boîte à idées, Relations, Chronologie, Analyse du manuscrit, Réglages et Aide (?).

## Écrire

### Chapitres et scènes

- **+** à côté de « Manuscrit » : nouveau chapitre. **+** à côté d'un chapitre : nouvelle scène.
- Touchez une scène pour l'ouvrir. Son titre se modifie directement en haut de la page.
- Au-dessus du texte, deux cadres : **Description du chapitre** et **Objectifs du récit**. Le petit bouton ⌃ à droite du titre du chapitre les masque ou les affiche.

### La barre d'outils

Annuler et rétablir, gras, italique, souligné, barré, alignements, style du paragraphe (Normal, Titre 1 à 3, Citation), listes, séparateur de scène ⁂, surligneur, effacer la mise en forme, image d'une fiche, **Aa** (police et taille), recherche, et le micro pour la dictée.

Sur téléphone et tablette, la barre tient sur une seule ligne : **faites-la défiler du doigt** vers la gauche pour voir les autres boutons. Le micro reste toujours visible à droite.

### Enregistrement

Le texte est enregistré automatiquement (réglable dans Réglages → Sauvegarde). Sans sauvegarde automatique : **Ctrl + S** ou le bouton **Enregistrer**. Le texte est de toute façon enregistré quand vous changez de scène.

### Image d'une fiche dans le texte

Bouton 🖼️ de la barre, puis choisissez la fiche. Si elle n'a pas encore d'image, choisissez-en une : elle est aussi ajoutée à la fiche. Touchez le nom sous l'image pour ouvrir la fiche.

## Dictée vocale

Touchez le **micro** de la barre, autorisez l'accès au micro la première fois, puis parlez. Le texte s'insère à l'endroit du curseur, phrase après phrase. Touchez à nouveau le micro pour arrêter.

Vous pouvez dicter la ponctuation : « virgule », « point », « point d'interrogation », « point d'exclamation », « deux points », « point virgule », « points de suspension », « ouvrez les guillemets », « fermez les guillemets », « à la ligne ».

**Deux moteurs**, au choix dans Réglages → Écriture → Dictée :

- **Reconnaissance du système** (Android seulement) : celle de Google, rapide. Selon votre téléphone, elle peut avoir besoin d'Internet.
- **Hors ligne (Whisper)** : tout se passe sur l'appareil, sans Internet, sur Android, Linux et Windows (sur ordinateur, c'est le seul moteur). Il faut d'abord télécharger un modèle une fois (bouton **Télécharger** dans les réglages, Wi-Fi conseillé) :
  - **Whisper small** (recommandé) : 640 Mo à télécharger, 360 Mo une fois installé ;
  - **Whisper base** : plus léger et plus rapide, mais moins précis.

  Le texte arrive phrase par phrase, une ou deux secondes après chaque pause. Au-dessus de la page, « Écoute… » puis « Transcription… » indiquent où en est la dictée. Quand vous arrêtez, la dernière phrase est encore transcrite.

Sous Linux, si le micro est inaccessible, installez `pulseaudio-utils` (`sudo apt install pulseaudio-utils`).

## Corriger

### Orthographe

Les mots inconnus sont soulignés en **rouge** ondulé. **Clic droit** (ou appui long) sur un mot souligné : choisissez une proposition, ou **Ajouter au dictionnaire**. Les noms de vos fiches (personnages, lieux…) sont acceptés automatiquement. Votre dictionnaire personnel se gère dans Réglages → Écriture.

### Grammaire

Le correcteur [Grammalecte](https://grammalecte.net) est intégré et fonctionne sans Internet : accords, conjugaisons, participes passés, homophones (a/à, ces/ses…), ponctuation. Les fautes sont soulignées en **bleu** ondulé. **Clic droit** sur une faute : l'explication, les corrections proposées (touchez-en une pour remplacer) et **Ignorer**.

Dans Réglages → Écriture, vous pouvez désactiver la grammaire, ou vérifier aussi la typographie fine (apostrophe typographique ’, espaces insécables avant ; : ! ?).

## Fiches

- **+** à côté de « Personnages », « Lieux »… : nouvelle fiche.
- Les champs d'une fiche viennent de son **modèle**. Pour les changer : Réglages → **Modèles de fiches**. Pour chaque champ : son nom, une explication, et son type (texte court, texte long, nombre, date, case à cocher, liste de choix, image, lien vers une autre fiche). **Nouveau type de fiche** crée par exemple « Objets » ou « Époques ».
- **Application** : modèles communs à tous vos romans. **Ce roman** : une version propre à ce roman, qui remplace celle de l'application pour lui seul.

## Relations entre fiches

Elles disent qui est quoi pour qui : « sœur de », « habite à », « rival de »…

- **Dans une fiche** : la section **Relations** est tout en haut. **Ajouter une relation** : la nature du lien (des propositions s'affichent en tapant), la fiche concernée et une précision facultative. La relation apparaît aussi dans l'autre fiche, sous « Indiquées dans d'autres fiches ».
- **Vue d'ensemble** : **Relations**, en bas du panneau de gauche. Un schéma montre les fiches reliées par des flèches, avec la nature du lien ; la liste à côté (ou en dessous sur téléphone) les reprend. Touchez une fiche du schéma pour ne voir que ses relations ; touchez un nom de la liste pour ouvrir la fiche. Le schéma se déplace et s'agrandit avec la souris ou les doigts.

## Chronologie

**Chronologie**, en bas du panneau de gauche : la frise de l'histoire, dans l'ordre des dates. Elle réunit :

- les **événements**, créés avec **Nouvel événement** (titre, date, fin facultative, personnages et lieux, ce qui se passe) ;
- les **scènes datées** : sous le titre d'une scène, touchez **Dater dans l'histoire** ; le bouton 👤+ à côté lie la scène à des personnages ou des lieux ;
- les **dates des fiches** : tout champ de type « Date » (par exemple « Naissance »).

Les dates sont du texte libre, bien rangées : `1892-03-14`, `14/03/1892 08h30`, `Jour 3`, `An 12`, ou `-52` (avant l'an 1). En haut de la frise, filtrez par personnage ou lieu.

## Boîte à idées

**Boîte à idées**, en bas du panneau de gauche. Tapez une idée dans le cadre du haut puis **Noter** (ou **Ctrl + Entrée**) ; sur Android, le micro permet de la dicter. Un mot précédé de `#` devient une étiquette (`#intrigue`) : touchez une étiquette pour ne voir que ces idées. Touchez une idée pour la compléter, la supprimer, ou **Créer la scène** dans le chapitre choisi.

## Analyse du manuscrit

Nombre de mots ou de signes par chapitre ou par scène, moyenne, chapitre le plus long, part des dialogues, et répartition estimée entre dialogues, action, narration et description.

## Synchronisation Nextcloud

Elle copie vos romans dans un dossier de votre Nextcloud et récupère ce que vous avez écrit sur un autre appareil.

1. Dans Nextcloud (navigateur) : votre avatar → **Paramètres personnels** → **Sécurité** → section **Appareils & sessions** : tapez `Atelier Roman`, puis **Créer un nouveau mot de passe d'application**. Copiez l'identifiant et le mot de passe affichés.
2. Dans Atelier Roman : Réglages → **Sauvegarde** → **Nextcloud** : activez la synchronisation, puis remplissez l'adresse du serveur (`https://…`), l'identifiant, le mot de passe d'application et le dossier. Touchez **Tester la connexion**.
3. Faites la même chose sur chaque appareil, avec le même dossier.

La synchronisation se fait à l'ouverture, au retour à la liste des romans, en fermant les réglages, et avec le bouton **Synchroniser**. **Rien n'est jamais écrasé** : si un texte a été modifié sur deux appareils, l'autre version devient une copie « (conflit …) » visible dans le panneau ; comparez, gardez le bon texte, puis supprimez la copie.

## Réglages

Bouton ⚙ en bas du panneau de gauche, ou en bas à gauche de l'accueil.

- **Apparence** : thème clair, sombre ou celui du système ; couleurs du fond et de la page ; taille de l'interface.
- **Écriture** : police, taille, interligne ; correcteurs d'orthographe et de grammaire ; moteur de dictée.
- **Sauvegarde** : dossier des romans, sauvegarde automatique et sa fréquence, Nextcloud.
- **Modèles de fiches** : voir « Fiches ».

## Raccourcis clavier

| Touches | Action |
| --- | --- |
| Ctrl + S | Enregistrer |
| Ctrl + Z / Ctrl + Maj + Z | Annuler / rétablir |
| Ctrl + B, Ctrl + I, Ctrl + U | Gras, italique, souligné |
| Ctrl + Entrée | Noter une idée (boîte à idées) |
| Clic droit | Corrections (orthographe et grammaire) |
