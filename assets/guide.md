# Guide de Graphiarium

Graphiarium sert à écrire un roman découpé en **chapitres** et en **scènes** (et, si vous le souhaitez, en **livres**), avec des **fiches** (personnages, lieux…), une **chronologie**, des **notes et idées**, des correcteurs d'orthographe et de grammaire, et la dictée vocale.

Vos romans sont de simples fichiers texte, rangés dans un dossier de votre appareil (par défaut `Documents/Romans`). Ils restent lisibles sans le logiciel.

## Pour commencer

Au **premier lancement**, deux réglages vous sont demandés avant d'arriver à l'accueil (ils restent modifiables dans Réglages → Sauvegarde) :

1. **Où ranger vos romans.** Sur ordinateur, n'importe quel dossier. Sur Android, choisissez de préférence **Documents/Graphiarium** : vos romans y sont visibles dans le gestionnaire de fichiers et **restent sur l'appareil si vous désinstallez l'application**. Android vous demande alors d'autoriser « Accès à tous les fichiers » pour Graphiarium : activez-le, puis revenez. Les romans déjà rangés dans l'application y sont copiés.
2. **Synchroniser avec un cloud** (facultatif) : votre compte Nextcloud ou un autre cloud WebDAV (voir la section « Synchronisation avec un cloud » plus bas). Si le cloud contient déjà vos romans, ils sont téléchargés en arrivant à l'accueil.

![L'écran d'accueil](resource:assets/captures/accueil.png)

- **Roman d'exemple** : sur l'écran d'accueil, touchez **Roman d'exemple** pour ouvrir « Le Port des Brumes ». Il contient un personnage, un lieu, une image liée et une petite chronologie : idéal pour essayer.
- **Nouveau roman** : touchez **Nouveau roman** et donnez-lui un titre. Un premier chapitre et une première scène sont créés. Le roman reçoit sa **propre copie** des modèles de fiches, des types de relations et du découpage choisis dans les réglages : si vous les modifiez plus tard dans l'application (par exemple en retirant un champ de la fiche Personnage), les romans déjà commencés ne changent pas.
- **Importer un manuscrit…** : crée un roman à partir d'un fichier **Word (.docx)**, **LibreOffice (.odt)** ou **Markdown (.md)**. Depuis Scrivener, novelWriter ou un autre logiciel, exportez d'abord en DOCX ou ODT. Un écran d'aperçu s'ouvre avant la création du roman (voir *Importer un manuscrit* plus bas).
- **Ouvrir un dossier…** : ouvre un roman rangé ailleurs. Il reste ensuite dans la liste « Mes romans ».
- **Gérer un roman** : le bouton ⋮ à droite de chaque roman permet de le **renommer** (titre et, au choix, nom du dossier), le **dupliquer**, le **déplacer** dans un autre dossier, **ouvrir son dossier** (sur ordinateur) ou le **mettre à la corbeille**. La **corbeille**, en bas de l'écran d'accueil, permet de restaurer un roman ou de le supprimer définitivement. Elle reste sur l'appareil : avec la synchronisation, un roman mis à la corbeille est aussi retiré du cloud, mais sa copie de la corbeille reste récupérable ici.

Dans un roman, le **panneau de gauche** liste le **Manuscrit** (livres, chapitres et scènes), puis l'**Univers** (les fiches, rangées par type). Sur téléphone, il s'ouvre avec le bouton ☰ en haut à gauche. En bas du panneau : Plan du roman, Notes et idées, Relations, Cartes, Lexique, Chronologie, Objectifs et statistiques, Analyse, Assistant IA (le cercle « IA »), Aperçu du livre, Exporter le livre, Réglages et Aide (?).

Sur ordinateur et tablette, le panneau a **trois parties** : Manuscrit, Univers, et les fonctions (Plan du roman… Réglages). Glissez la **poignée** (le petit trait) entre deux parties pour changer leur hauteur ; chaque partie a son ascenseur quand son contenu dépasse. Ces hauteurs, comme la **taille de la fenêtre** (et si elle était agrandie), sont retenues pour la prochaine ouverture sur le même ordinateur.

**Ce guide** : sur grand écran, le sommaire est à gauche ; sur téléphone, bouton **Sommaire**. Touchez un titre pour y aller. Le champ **Chercher dans le guide** n'affiche que les parties qui contiennent tous les mots tapés (sans tenir compte des accents ni des majuscules), mots surlignés. Pour chercher une expression exacte, mettez-la entre guillemets : `point de vue` trouve les parties qui contiennent ces trois mots, n'importe où ; `"point de vue"` (ou « point de vue ») ne trouve que l'expression entière.

![Un roman ouvert : le panneau de gauche et l'éditeur](resource:assets/captures/editeur.png)

### Interface compacte (téléphone)

Sur téléphone, Graphiarium utilise une interface pensée pour les petits écrans (Réglages → Apparence → **Interface** : automatique, compacte ou complète) :

- **en haut**, le titre du roman et cinq icônes : 📁 **manuscrit et fiches** (le panneau glisse depuis la gauche), ✎ **écrire** (revient à la dernière scène ouverte), 📖 **aperçu du livre**, ⚙ **réglages**, ☰ **le reste** (notes et idées, relations, chronologie, analyse, assistant IA, export, synchronisation, aide) ;
- à droite du titre du chapitre, le bouton à curseurs affiche sa description et ses objectifs ;
- la **mise en forme** tient sur une ligne qui défile au doigt ;
- **en bas** : les mots de la scène et du roman, un **gros bouton de dictée** au centre, le cercle « IA » (synonymes, reformuler, corriger, développer, mode concentration) et l'**ampoule**, pour noter une idée sans quitter le texte ;
- **pendant la frappe** (clavier ouvert sur le texte), seuls le récit et la barre de mise en forme restent à l'écran : la barre du haut, le titre du chapitre, la datation, les fiches liées, la fiche de scène et la barre du bas reviennent dès que le clavier se ferme (pendant une dictée, la barre du bas reste pour pouvoir l'arrêter).

![L'interface compacte sur téléphone](resource:assets/captures/compacte.png)

## Écrire

### Livres, chapitres et scènes

Le manuscrit est découpé par défaut en **chapitres**, eux-mêmes découpés en **scènes** (Chapitre > Scène). Un long roman ou une saga peut ajouter un ou plusieurs niveaux au-dessus, que vous nommez vous-même : **Livre** > Chapitre > Scène, **Tome > Partie** > Chapitre > Scène, **Acte** > Chapitre > Scène… Ces niveaux s'appellent ici des *regroupements*.

- **+** à droite de « Manuscrit » : nouveau **chapitre**, ou nouveau regroupement du plus haut niveau (par exemple un nouveau **Tome**). **+** à droite d'un regroupement : un regroupement du niveau en dessous (une **Partie** dans un Tome) ou un chapitre. **+** à droite d'un chapitre : nouvelle scène.
- La flèche à gauche d'un regroupement ou d'un chapitre le **plie ou le déplie**. Les scènes d'un chapitre ne s'affichent que s'il est déplié ; le chapitre de la scène ouverte est déplié tout seul.
- **Glisser-déposer** : attrapez une scène, un chapitre ou un regroupement avec la souris (sur tablette ou téléphone : appui long) et lâchez-le à sa nouvelle place. Lâché **sur** un chapitre, une scène va à la fin de ce chapitre ; lâché **sur** un regroupement, un chapitre (ou un regroupement d'un niveau plus bas) va à la fin de celui-ci ; lâché **entre** deux éléments, il se range entre eux. Les fichiers sont renumérotés tout seuls.
- Le bouton **⋮** d'un regroupement ou d'un chapitre (ou un clic droit) permet de le **renommer** ou de le **supprimer**. Un élément supprimé n'est pas perdu tout de suite : il est rangé dans le dossier de l'application (`elements-supprimes`). Pour le remettre : bouton **⋮** à droite de « MANUSCRIT » → **Éléments supprimés…** : la liste des scènes, chapitres et fiches supprimés de ce roman sur cet appareil, avec la date ; **Restaurer** remet l'élément à sa place (une scène dont le chapitre a disparu va dans le dernier chapitre), la corbeille l'efface pour de bon.
- **Pages hors récit** : avertissement, remerciements, note de l'auteur, dédicace… Bouton **⋮** du chapitre → **Classer hors récit**. Une page hors récit n'a qu'un seul texte (s'il y avait plusieurs scènes, elles sont réunies dans la première, les autres vont dans les éléments supprimés) ; son titre s'affiche en italique. Elle n'est **pas numérotée** (les chapitres suivants gardent leur numéro de récit), ses mots ne comptent ni dans le total du roman ni dans les objectifs, et elle est laissée de côté par les analyses, le plan et l'assistant IA. Elle reste dans l'aperçu et dans les exports, à sa place, avec son seul titre. Au-dessus de son texte, seul le **statut** est proposé (ni date dans l'histoire, ni fiches liées, ni fiche de scène). **Remettre dans le récit** (même menu) annule le classement.
- Touchez une scène pour l'ouvrir. Son titre se modifie directement en haut de la page.
- **Reprendre où vous en étiez** : en revenant à la liste des romans puis en rouvrant le même roman, Graphiarium rouvre ce que vous aviez quitté (la même scène, ou la fiche, le plan…), le curseur à la même place et le texte défilé au même endroit ; sur ordinateur, vous pouvez reprendre la frappe aussitôt. Cette position est propre à chaque appareil.
- Au-dessus du texte, deux cadres : **Description du chapitre** et **Objectifs du récit**. Le petit bouton ⌃ à droite du titre du chapitre les masque ou les affiche.
- **Filtrer** : le bouton entonnoir à droite de « Manuscrit » n'affiche que les scènes d'un **statut** (avec le nombre de scènes de chacun) ou d'une **étiquette**. « Tout afficher » enlève le filtre.

#### Statut, fiche et étiquettes d'une scène

Sous le titre de la scène, à côté de la date et des fiches liées :

- **Statut** : par défaut À écrire, Premier jet, Révisé, Relu ou Final. Une **pastille de couleur** le rappelle devant chaque scène dans le panneau de gauche, et l'écran **Objectifs et statistiques** fait le décompte (« 1 scène sur 2 en premier jet »).
- **Choisir ses statuts** : Réglages → **Écriture** → **Statuts des scènes** pour tous vos romans (synchronisés avec eux), ou Réglages → **Ce roman** → **Statuts propres à ce roman** pour un seul roman. Touchez un statut pour le **renommer** ou changer sa **couleur** ; les flèches changent l'**ordre** ; **Ajouter un statut**, la corbeille pour en **retirer** un. Une scène sans statut prend le premier de la liste si elle est vide, le deuxième sinon. Renommer un statut ne touche pas aux scènes : celles qui portent l'ancien nom prennent le nouveau. Une scène dont le statut a été retiré le garde, affiché en gris, jusqu'à ce que vous lui en choisissiez un autre.

  ![Statuts propres à un roman](resource:assets/captures/statuts-scenes.png)

- **Fiche de scène** : **point de vue** (le personnage par les yeux de qui la scène est racontée), **but**, **conflit**, **issue**, **jour de l'histoire**, et des **étiquettes** libres (intrigue, flash-back, à revoir…), affichées en #étiquette. Ces champs se modifient comme ceux d'une fiche : Réglages → **Modèles de fiches** → **Scènes** (ajouter, renommer, retirer un champ). Tout est rangé dans l'en-tête du fichier de la scène.

![Glisser une scène vers un autre chapitre](resource:assets/captures/glisser.png)

#### Structure du manuscrit

- **Créer vos structures** : Réglages → Écriture → **Structure des nouveaux romans** → **Nouvelle structure…**. Tapez les niveaux au-dessus du chapitre, du plus grand au plus petit, séparés par « > » : par exemple `Tome > Partie` (ou rien, pour commencer au chapitre). Le chapitre est toujours ajouté en dessous ; la case **Les chapitres se divisent en scènes** dit s'il contient des scènes. Le crayon modifie une structure, la corbeille la retire de la liste (les romans qui l'utilisent la gardent).
- **Chapitre seul** : décochez cette case (ou choisissez la structure « Chapitre »). Chaque chapitre est alors une seule ligne du panneau : touchez-la pour écrire directement dedans. **Ctrl + N** crée alors un nouveau chapitre. Si des chapitres avaient déjà plusieurs scènes, ils les gardent et les affichent ; rien n'est fusionné ni perdu.
- **Pour tous les romans** : choisissez la **Structure par défaut** dans la même section. Elle est copiée dans chaque nouveau roman ; les romans déjà commencés ne changent pas.
- **Pour un roman en particulier** : ouvrez les Réglages depuis ce roman, onglet **Ce roman** (la structure du roman y est affichée), ou bouton **⋮** à droite de « Manuscrit » ; choisissez une structure de la liste ou **Nouvelle structure…**. La structure est inscrite dans le dossier du roman (`projet.json`) : elle est la même sur tous vos appareils synchronisés. Un roman créé avant la version 0.28 reçoit, à sa première ouverture, la structure par défaut des réglages.

![La structure d'un roman, menu ⋮ à droite de « Manuscrit »](resource:assets/captures/decoupage.png)

Quand vous changez la structure d'un roman, l'application montre ce qui va changer et demande confirmation ; les textes ne changent jamais. Un **niveau ajouté** range le contenu existant dans un premier élément (« Tome I », « Partie I »…) que vous pouvez renommer. Un **niveau retiré** disparaît et son contenu prend sa place, dans le même ordre. Les niveaux sont reconnus par leur nom : passer de `Livre` à `Tome > Partie` retire les livres puis ajoute les tomes et les parties. Dans l'aperçu et dans les exports, chaque regroupement a sa page de titre avant son premier chapitre (« TOME I », puis « PARTIE I »…).

![Un roman en deux livres](resource:assets/captures/livres.png)

### La barre d'outils

Annuler et rétablir, gras, italique, souligné, barré, alignements, style du paragraphe (Normal, Titre 1 à 3, Citation), listes, séparateur de scène ⁂, **caractères spéciaux**, **note**, surligneur, **pinceau**, effacer la mise en forme, image d'une fiche, **Aa** (typographie à l'écran), **lecture à voix haute**, **instantanés**, **commentaires**, **rechercher et remplacer**, puis, après un trait, le micro pour la dictée. Laissez la souris sur un bouton pour voir son nom et son **raccourci clavier**.

**Lignes vides** : appuyez sur Entrée sur une ligne vide pour sauter des lignes (après un exergue en citation, avant une chute…). Elles sont gardées, dans l'aperçu et dans les exports aussi (en Markdown, une ligne sautée s'écrit `&nbsp;`). Les lignes vides au tout début et à la toute fin d'une scène sont retirées.

**Alignement** : les boutons d'alignement montrent celui du paragraphe où se trouve le curseur. Un paragraphe justifié (ou centré, aligné à droite) transmet son alignement au suivant quand vous appuyez sur Entrée, même en sautant une ligne ; il reste en place jusqu'à ce que vous en choisissiez un autre.

Un **⁂** tapé seul sur sa ligne devient un séparateur de scène, comme celui du bouton ⁂ de la barre.

**Sélectionner** : double clic sur un mot, **triple clic** pour tout le paragraphe, Ctrl + A pour toute la scène.

**Pinceau** (reproduire la mise en forme) : placez le curseur dans un texte dont la mise en forme vous plaît (gras, italique, titre, citation, alignement…), touchez le pinceau, puis sélectionnez le texte à mettre pareil. Un **double clic** sur le pinceau le garde actif pour plusieurs passages ; **Échap** ou un nouveau clic l'arrête.

Tous les boutons tiennent sur une seule ligne. Le bouton **Mode concentration** (plein écran) est à gauche du titre du chapitre ; l'**Aperçu du livre** est dans le panneau de gauche.

### Caractères spéciaux

Le bouton **caractères spéciaux** de la barre d'outils (ou **Ctrl + Maj + C**) ouvre une fenêtre à onglets ; touchez un caractère pour l'insérer au curseur :

- **Majuscules accentuées** : À, É, È, Ê, Ç, Œ, Æ… (difficiles à taper sur un clavier AZERTY), et les **Minuscules** d'autres langues (ñ, ø, ß…).
- **Ponctuation** : guillemets « » “ ” ‹ ›, tirets — –, points de suspension …, astérisme ⁂, **espace insécable** et **espace fine insécable**…
- **Symboles** : ©, °, €, ½, flèches, étoiles ★, cœurs ♥, coches ✓… et **Grec**.
- **Récents** : les derniers caractères insérés, retenus d'une fois sur l'autre.
- **Styles de lettres** : tapez un texte (ou sélectionnez-le avant d'ouvrir la fenêtre) et choisissez parmi 15 styles : **gras** 𝐀, *italique* 𝐴, cursive 𝒜 𝓐, gothique 𝔄, ajourée 𝔸, sans empattement 𝖠, machine à écrire 𝙰, petites capitales ᴀ, cerclées Ⓐ… Les accents sont gardés. Ce ne sont pas des polices mais d'autres caractères : ils s'affichent partout (y compris en PDF, grâce aux polices de secours incorporées), mais le correcteur, la recherche et les lecteurs d'écran ne les lisent pas comme du texte. À réserver aux titres, enseignes, lettres ou effets ponctuels.

![Les styles de lettres, avec la casse de la sélection](resource:assets/captures/caracteres.png)

Si du texte est sélectionné, l'onglet **Styles de lettres** propose aussi de changer sa **casse** : MAJUSCULES (accents gardés : « école » devient « ÉCOLE »), minuscules, Début de phrase ou Chaque Mot.

### Instantanés

Avant une grosse réécriture, le bouton **horloge** de la barre ouvre les **instantanés** de la scène : **Prendre un instantané** garde une copie datée du texte, avec une note facultative (« avant de réécrire la fin »). Choisissez un instantané pour le **comparer** au texte actuel (les passages qui diffèrent sont surlignés), puis **Restaurer cet instantané** si vous préférez l'ancienne version : le texte actuel est d'abord gardé dans un instantané, et **Ctrl + Z** annule la restauration.

Graphiarium prend aussi un instantané **automatique** avant chaque remplacement par l'IA (Reformuler, Développer, Corriger), avant **Tout remplacer** dans la scène et avant un remplacement dans tout le manuscrit. Les 30 derniers automatiques sont gardés par scène ; ceux que vous prenez vous-même ne sont jamais effacés (la corbeille d'un instantané le supprime). Les instantanés sont rangés dans le dossier `instantanes` du roman, donc synchronisés.

### Commentaires en marge

Pour noter une remarque sur un passage sans toucher au texte (« à vérifier », « trop long ? ») : sélectionnez le passage, puis le bouton **bulle +** de la barre. Choisissez la **couleur** du commentaire dans la fenêtre (À revoir, À corriger, Idée, Question, Réussi…) : le passage commenté est **surligné de cette couleur** ; le nombre de commentaires de la scène s'affiche sur le bouton. Sans sélection, ce bouton ouvre la **liste des commentaires** de la scène : cochez ceux qui sont traités, **Aller** sélectionne le passage dans le texte, **Modifier** ou **Retirer** le commentaire. **Modifier** permet aussi de changer la couleur. **Tous les commentaires du roman** les liste scène par scène, avec un filtre par couleur ; touchez-en un pour ouvrir sa scène au bon endroit. Les commentaires sont gardés dans la scène (ils ne sont jamais exportés dans le livre) et suivent le passage même si le texte autour change ; si le passage est réécrit, le commentaire reste dans la liste.

**Gérer les couleurs** (dans la fenêtre du commentaire, ou **Réglages > Écriture > Couleurs des commentaires**) : renommez, recolorez, ajoutez, retirez ou réordonnez les couleurs. La palette vaut pour tous vos romans et est synchronisée avec eux ; la première couleur est proposée au départ, puis la dernière choisie. Un commentaire garde sa couleur même si elle est retirée de la palette (elle apparaît alors « Hors palette »).

### Lecture à voix haute

Le bouton **haut-parleur** de la barre lit la scène à voix haute, paragraphe par paragraphe, depuis le curseur (ou seulement la sélection) : le paragraphe lu est sélectionné. Retouchez le bouton pour arrêter. C'est le meilleur moyen d'entendre une répétition, une phrase bancale ou un dialogue raide.

- **Android** : la voix de synthèse du téléphone ou de la tablette (Google, Samsung…).
- **Windows** : la voix française de Windows (Hortense, Julie ou Paul). Si le texte est lu avec un accent anglais, ajoutez une voix française : Paramètres de Windows → Heure et langue → Voix (ou Langue → Français → Options → Synthèse vocale).
- **Linux** : une voix française hors ligne est téléchargée une fois, à la première lecture ou dans Réglages → Écriture → **Lecture à voix haute**, où l'on choisit entre deux voix :
  - **Piper « Siwis »** (67 Mo) : légère et rapide ;
  - **Kokoro-82M « Siwis »** (132 Mo) : plus naturelle, un peu plus lente à préparer chaque paragraphe (le suivant est préparé pendant la lecture du précédent).

  Chaque voix se télécharge et se supprime à part ; on peut changer de voix à tout moment. Les deux ont besoin du paquet `espeak-ng` (installé avec le paquet `.deb` ; sinon `sudo apt install espeak-ng`).

La **vitesse** se règle dans Réglages → Écriture → Lecture à voix haute.

### Sprint d'écriture

Le bouton **minuteur** en bas à droite de l'éditeur lance un **sprint** de 10, 15, 25, 45 ou 60 minutes : le temps restant et les mots écrits depuis le début du sprint s'affichent à sa place (■ l'arrête). À la fin, Graphiarium affiche le bilan. À côté du minuteur : les mots écrits **aujourd'hui**, ou la **séance** en cours si vous avez fixé un objectif de séance.

**Défilement « machine à écrire »** (Réglages → Apparence) : la ligne que vous écrivez reste au milieu de l'écran, le texte monte au lieu que le curseur descende.

### Rechercher et remplacer

**Scène ou manuscrit** : la barre de recherche et la fenêtre de recherche dans le manuscrit ont toutes deux, à droite, le choix **Scène | Manuscrit**. Graphiarium retient votre dernier choix : le bouton 🔍 de la barre, **Ctrl + F** et **Ctrl + H** ouvrent ensuite cette recherche-là (dans la scène ouverte, ou dans tout le manuscrit). Le texte cherché et les options passent de l'une à l'autre. **Ctrl + Maj + F** ouvre toujours la recherche dans tout le manuscrit.

**Dans la scène** : le bouton 🔍 de la barre (ou **Ctrl + F**) ouvre la recherche sous la barre d'outils. Toutes les occurrences sont surlignées en **jaune**, celle en cours en **orange**, avec leur nombre (« 2 sur 7 »). **Entrée** passe à la suivante, **Maj + Entrée** à la précédente. **Aa** respecte les majuscules, **Mot entier** ignore les mots qui ne font que contenir le texte cherché. La flèche ⌄ à gauche (ou **Ctrl + H**) affiche **Remplacer par** : **Remplacer** change l'occurrence en cours, **Tout remplacer** les change toutes d'un coup (un seul **Ctrl + Z** annule tout). **Échap** ferme la recherche.

**Dans tout le manuscrit** : **Manuscrit** dans la barre de recherche (ou **Ctrl + Maj + F**) ouvre une fenêtre qui cherche dans **toutes les scènes**, dans l'ordre de lecture, avec les mêmes options (Aa, Mot entier). Les passages trouvés sont listés par chapitre et par scène : touchez-en un pour ouvrir sa scène, l'occurrence sélectionnée. **Tout remplacer** change toutes les occurrences du manuscrit, après confirmation. Ce remplacement ne s'annule pas par Ctrl + Z, mais un **instantané** de chaque scène modifiée est pris juste avant (voir « Instantanés ») ; une copie est aussi gardée dans le dossier de l'application (`versions-ecartees`). La mise en forme (gras, italique…) est conservée ; une occurrence à moitié mise en forme est signalée, à remplacer dans sa scène. Les notes ne sont pas modifiées.

Si la fenêtre est trop étroite (téléphone, tablette), **faites défiler la barre du doigt** vers la gauche pour voir les autres boutons.

### Mode concentration

Le bouton plein écran, à gauche du titre du chapitre, masque tout sauf la page : plus de panneau, plus de barre d'outils, un texte plus grand. En haut, seuls restent le nombre de mots, le micro et le bouton de sortie. **Échap** (ou ce bouton) ramène l'affichage normal. La taille et l'interligne de ce mode se règlent à part (Réglages → Apparence).

### Aperçu du livre

Le bouton 📖 montre le roman **mis en pages** comme un livre imprimé, au format choisi (poche, roman, A5, grand format, A4), avec le **nombre de pages** en haut. Chaque chapitre commence sur une nouvelle page ; les scènes sont séparées par ⁂. Les pages sont à l'échelle réelle à 100 % ; les loupes réduisent ou agrandissent, le bouton de format en change. L'aperçu s'ouvre sur la page de la scène en cours ; **Échap** le ferme. Il suit la **typographie d'impression** (Réglages → **Impression** : police du livre, corps, interligne, marges, alignement, alinéa, titres de chapitre, lettrine), et non celle de l'écran.

### Enregistrement

Le texte est enregistré automatiquement (réglable dans Réglages → Sauvegarde : dès que vous faites une pause, ou toutes les 30 secondes, 1 minute, 5 minutes…). Sans sauvegarde automatique : **Ctrl + S** ou le bouton **Enregistrer**. Le texte est de toute façon enregistré quand vous changez de scène. Les **nombres de mots** (scène, chapitre, roman) se mettent à jour une seconde après chaque modification, sans attendre l'enregistrement : couper un passage d'une scène pour le coller dans une autre se voit aussitôt dans le panneau.

**En quittant Graphiarium** (ordinateur) : s'il reste des modifications non enregistrées, ou pas encore envoyées vers le cloud, une question s'affiche : **Enregistrer avant de quitter ?** **Oui, enregistrer** (le choix par défaut : touche Entrée) enregistre tout, synchronise, puis ferme le logiciel. **Quitter sans enregistrer** abandonne les modifications non enregistrées ; **Annuler** revient au texte. Sur **Android**, une application peut être fermée à tout moment sans prévenir : Graphiarium enregistre donc tout et synchronise dès que vous la quittez (bouton d'accueil, changement d'application).

### Notes

Le bouton **Note** de la barre ajoute une note à l'endroit du curseur : tapez son texte, puis **OK**. Un petit numéro apparaît dans le texte ; touchez-le pour relire, modifier ou supprimer la note (texte vidé). Il n'y a qu'une sorte de note : leur place (bas de page, fin de chapitre ou fin du livre) se choisit **au moment de l'export**. Les notes ne comptent pas dans le nombre de mots. En Markdown, une note s'écrit `^[texte de la note]`.

### Image d'une fiche dans le texte

Bouton 🖼️ de la barre, puis choisissez la fiche. Si elle n'a pas encore d'image, choisissez-en une : elle est aussi ajoutée à la fiche. Touchez le nom sous l'image pour ouvrir la fiche.

## Dictée vocale

Touchez le **micro** de la barre, autorisez l'accès au micro la première fois, puis parlez. Le texte s'insère à l'endroit du curseur, phrase après phrase. Touchez à nouveau le micro pour arrêter.

Vous pouvez dicter la ponctuation : « virgule », « point », « point d'interrogation », « point d'exclamation », « deux points », « point virgule », « points de suspension », « ouvrez les guillemets », « fermez les guillemets », « à la ligne ».

**Deux moteurs**, au choix dans Réglages → Écriture → Dictée :

- **Reconnaissance du système** (Android seulement) : celle de Google, rapide. Selon votre téléphone, elle peut avoir besoin d'Internet.
- **Hors ligne (Whisper)** : tout se passe sur l'appareil, sans Internet, sur Android, Linux et Windows (sur ordinateur, c'est le seul moteur). Il faut d'abord télécharger un modèle une fois (bouton **Télécharger** dans les réglages, Wi-Fi conseillé) :
  - **Whisper base** (160 Mo installé) : plus léger et plus rapide, mais moins précis ;
  - **Whisper small** (recommandé) : 640 Mo à télécharger, 360 Mo une fois installé ;
  - **Whisper medium** : plus précis que small, mais nettement plus lent (1,9 Go à télécharger, 950 Mo installé). Pour un ordinateur puissant ;
  - **Whisper large-v3 turbo** : le plus précis, et plus rapide que medium (560 Mo à télécharger, 1 Go installé). Pour un ordinateur puissant.

  Le texte arrive phrase par phrase, une ou deux secondes après chaque pause. Au-dessus de la page, « Écoute… » puis « Transcription… » indiquent où en est la dictée. Quand vous arrêtez, la dernière phrase est encore transcrite.

Sous Linux, si le micro est inaccessible, installez `pulseaudio-utils` (`sudo apt install pulseaudio-utils`).

## Corriger

### Orthographe

Les mots inconnus sont soulignés en **rouge** ondulé. **Clic droit** (ou appui long) sur un mot souligné : choisissez une proposition, ou **Ajouter au dictionnaire**. Les noms de vos fiches (personnages, lieux…) sont acceptés automatiquement. Votre dictionnaire personnel se gère dans Réglages → Écriture → **Ouvrir la liste** : pour chaque mot, une définition facultative et une case **Corbeille** ; **Enregistrer** applique les changements. Il est rangé avec vos romans (dossier `_dictionnaire`), donc partagé par tous vos appareils grâce à la synchronisation.

### Grammaire

Le correcteur [Grammalecte](https://grammalecte.net) est intégré et fonctionne sans Internet : accords, conjugaisons, participes passés, homophones (a/à, ces/ses…), ponctuation. Les fautes sont soulignées en **bleu** ondulé. **Clic droit** sur une faute : l'explication, les corrections proposées (touchez-en une pour remplacer) et **Ignorer**.

Dans Réglages → Écriture, vous pouvez désactiver la grammaire.

### Typographie fine

En français, un roman s'écrit avec l'apostrophe courbe **’** (et non l'apostrophe droite ' de la machine à écrire), les guillemets **« »** pour les dialogues (et non les guillemets droits " "), et avec une **espace insécable** avant ; : ! ? » et après « (elle empêche le signe de partir seul à la ligne). Réglages → Écriture → **Typographie fine** propose quatre règles : **apostrophe typographique**, **guillemets de dialogue**, **espaces en trop** (double espace, espace en début de paragraphe) et **espaces insécables**. Pour chacune, deux cases, cochées par défaut (les guillemets n'ont que la seconde, Grammalecte ne les vérifie pas) :

- **Signaler (Grammalecte)** : les écarts déjà présents dans le texte sont soulignés en bleu, avec la correction au clic droit (si la grammaire est activée).
- **Corriger automatiquement** : la correction se fait d'elle-même pendant que vous tapez ou dictez (' devient ’, la deuxième espace est ignorée, l'espace devant ? devient insécable, ou est ajoutée si vous l'avez oubliée). **Ctrl+Z** annule une correction dont vous ne voulez pas. Les deux-points ne reçoivent d'espace que si vous en tapez une, pour respecter les heures (10:30) et les adresses. Les mêmes corrections servent à **Importer avec corrections** et **Coller avec corrections** (voir *Importer un texte ou une image*). Avec les claviers qui envoient le mot en cours d'un bloc (méthodes de saisie d'Ubuntu, claviers de téléphone), l'apostrophe est corrigée au plus tard quand vous tapez la lettre suivante. La correction ne touche que ce que vous tapez : pour un texte déjà écrit ou importé, utilisez le clic droit sur le soulignement bleu.

**Guillemets de dialogue** : chaque guillemet droit **"** que vous tapez devient **«** ou **»**, de façon intelligente : le premier ouvre, le suivant ferme, et ainsi de suite (les guillemets impairs sont ouvrants, les pairs fermants). Graphiarium regarde le texte de la scène avant le curseur : les « » déjà présents comptent, et un dialogue ouvert dans un paragraphe peut se fermer dans un suivant. Avec les **espaces insécables**, l'espace est placée d'elle-même : « Bonjour. ». La même conversion s'applique à **Importer avec corrections**, **Coller avec corrections**, à la dictée, et au **Nettoyer la typographie** de l'import d'un manuscrit (le compte repart de zéro à chaque scène importée).

## Plan du roman

**Plan du roman**, en bas du panneau de gauche, montre tout le manuscrit d'un coup d'œil, de deux façons :

- **Tableau de liège** : une carte par scène, rangées par chapitre, avec le statut (pastille de couleur), le résumé de la fiche de scène ou, à défaut, le début du texte, et le nombre de mots. **Appuyez longuement** sur une carte et glissez-la sur une autre pour placer la scène juste avant, ou sur le titre d'un chapitre pour la mettre à la fin de ce chapitre. Touchez une carte pour ouvrir la scène.
- **Tableau des scènes** : un tableau avec une ligne par scène : chapitre, scène, statut, point de vue, date dans l'histoire, mots, but… Touchez un en-tête pour **trier**, une ligne pour ouvrir la scène. Le bouton à colonnes, à droite, choisit les colonnes affichées (les champs de la fiche de scène y sont proposés) ; ce choix est retenu.

Le **Tableau des scènes** peut aussi afficher la colonne **Étape (structure)** : l'étape de la structure narrative à laquelle la scène est rattachée.

## Structure narrative

**Structure narrative**, en bas du panneau de gauche (sous Plan du roman), aide à construire et vérifier le récit. Trois onglets :

**Structure** : choisissez une structure pour le roman :

- **Structure en trois actes** (exposition, élément déclencheur, premier nœud, complications, point médian, crise, climax, dénouement) ;
- **Le voyage du héros** (Campbell, Vogler : douze étapes, du monde ordinaire au retour avec l'élixir) ;
- **La méthode Flocon** (Ingermanson : dix étapes de préparation, d'une phrase jusqu'au premier jet ; chaque étape a sa zone de travail) ;
- **La structure en sept points** (Dan Wells : accroche, pivots, pincements, point médian, résolution) ;
- **Save the Cat** (Blake Snyder : quinze battements, de l'image d'ouverture à l'image finale) ;
- **Le schéma quinaire** (situation initiale, élément perturbateur, péripéties, résolution, situation finale) ;
- **Kishōtenketsu** (quatre temps, sans conflit obligatoire).

![La structure Save the Cat : frise, étapes et scènes rattachées](resource:assets/captures/structure.png)

Chaque étape est expliquée, avec des questions pour guider l'écriture, sa **place conseillée** dans le livre (en pourcentage et en mots, calculés sur l'objectif du roman s'il est fixé, sinon sur la longueur actuelle) et une zone de **notes**. **Rattacher des scènes** associe des scènes à l'étape (une scène appartient à une seule étape ; on peut aussi la choisir dans la **fiche de scène**). Graphiarium indique alors si la scène tombe **à sa place**, **tôt** ou **tard**, et la **frise** en haut montre les étapes (traits numérotés) et les scènes rattachées (pastilles) sur toute la longueur du livre. Changer de structure ne perd rien : les rattachements et notes de l'ancienne sont gardés et réapparaissent si vous y revenez.

**Arcs des personnages** : l'évolution intérieure d'un personnage. Ajoutez un arc (**positif**, **plat**, **désillusion**, **chute**, **corruption**, d'après K. M. Weiland), choisissez le personnage, puis notez pour chaque étape ce qui se passe et dans quelle scène.

![L'arc positif d'un personnage](resource:assets/captures/arcs.png)

**Grille POEDEM** : pour chaque scène, six questions qui vérifient qu'elle « travaille » : **P**ersonnage (qui vit la scène ?), **O**bjectif (que veut-il ?), **E**njeu (que se passe-t-il s'il échoue ?), **D**écision (quel choix fait-il ?), **É**motion (que ressent-il ?), **M**anque (ce que la scène ne résout pas encore). Le compteur (par exemple 4/6) signale les scènes à renforcer. La même grille est dans la **fiche de scène**.

![La grille POEDEM d'une scène](resource:assets/captures/poedem.png)

Tout est enregistré dans le roman (fichier `structure.json` et en-tête des scènes), donc synchronisé avec vos autres appareils.

## Fiches et Univers

- Dans le panneau de gauche, la section **Univers** regroupe les fiches par type (Personnages, Lieux…). Chaque type est **fermé** par défaut : touchez-le pour l'ouvrir et voir ses fiches, retouchez-le pour le refermer. La flèche à côté d'« Univers » replie toute la section.
- **+** à côté d'un type : nouvelle fiche.
- **Vue Univers** : touchez **UNIVERS** (ou le bouton ▦) pour voir toutes les fiches en **cartes**, avec un filtre par type et une recherche. Touchez une carte pour ouvrir la fiche. Ce qu'affichent les cartes (nom, type, image, rôle, nombre de relations et de scènes, ou de chapitres si le roman n'a pas de scènes) et leur taille se règlent dans Réglages → **Univers**.
- Une **date souple** s'écrit librement : une date précise (« 12 mars 1908 », « 12/03/1908 ») ou approximative (« vers 1908 », « printemps 1912 », « fin 1914 », « années 1920 »). L'icône calendrier, à droite du champ, ouvre le sélecteur de date et écrit la date choisie en toutes lettres. Sous le champ, Graphiarium montre ce qu'il a compris (« Compris : ≈ printemps 1912 ») : c'est cette date qui range la fiche dans la chronologie. Un texte sans année (« avant la guerre ») est gardé tel quel, mais ne sert pas à la chronologie. Le champ « Naissance » des nouveaux romans est une date souple ; dans un roman existant, choisissez **Date souple** comme type du champ dans Réglages → Modèles de fiches (les dates déjà saisies restent valables).
- Les champs d'une fiche viennent de son **modèle**. Pour les changer : Réglages → **Modèles de fiches**. Pour chaque champ : son nom, une explication, et son type (texte court, texte long, nombre, date du calendrier, date souple, case à cocher, liste de choix, image, lien vers une autre fiche). **Nouveau type de fiche** crée par exemple « Objets » ou « Époques ».
- **Onglets** : dans le même écran, « Ajouter un onglet » (Identité, Apparence, Histoire…) range les champs de la fiche en onglets. Chaque champ choisit son onglet dans la liste « Onglet » ; le menu ⋮ d'un onglet le renomme ou le supprime (ses champs vont alors dans un autre onglet), et la flèche ‹ l'avance d'une place. Sans onglet, les champs se suivent comme avant.
- **Application** : modèles communs à tous vos romans, copiés dans chaque nouveau roman. **Ce roman** : la version propre à ce roman, qui remplace celle de l'application pour lui seul.
- Le modèle **Scènes** (icône de clap) n'est pas un type de fiche : il définit la **fiche de scène** (point de vue, but, conflit…).
- **Renommer partout** : quand vous changez le nom d'une fiche (« Alice Morvan » devient « Alice Lebrun »), un bandeau propose de remplacer aussi le nom dans le manuscrit : le nom complet, et chaque mot qui change (« Morvan » → « Lebrun »). Chaque bouton ouvre la recherche dans tout le manuscrit, mots entiers et majuscules respectées : vous voyez les passages avant de tout remplacer. **Non merci** ferme le bandeau.

![Une fiche de personnage](resource:assets/captures/fiche.png)

### Repérer les personnages et lieux d'un passage

Dans l'éditeur, le bouton **Repérer** (en bas, après Développer) demande à l'IA de relever, dans la **sélection** ou, sans sélection, dans **toute la scène**, les personnages et les lieux nommés qui **n'ont pas encore de fiche**. Une liste les présente : type (Personnage ou Lieu), nom, courte description tirée du passage et une case à cocher. **Tout accepter** ou **Tout rejeter**, puis **Créer les fiches** : les fiches cochées sont créées dans l'Univers, la description dans leurs notes. Complétez-les ensuite avec « Générer ou compléter une fiche avec l'IA ».

### Générer ou compléter une fiche avec l'IA

En haut d'une fiche, **Générer / compléter** (le cercle « IA »). Décrivez en quelques mots ce que vous voulez (facultatif), puis :

- **S'appuyer sur le manuscrit** : l'IA lit les passages où le nom de la fiche apparaît, et les résumés des chapitres s'il y en a (Assistant IA → Résumés).
- **Garder ce qui est déjà rempli** : seuls les champs vides sont proposés. Décochez-le pour que l'IA puisse aussi améliorer les champs remplis.

L'IA propose une valeur pour chaque champ ; l'ancienne valeur est affichée barrée. **Cochez ce que vous gardez**, puis **Remplir la fiche**. Les images et les liens vers d'autres fiches ne sont jamais touchés. L'IA utilisée est celle choisie dans Réglages → Assistant IA (sur l'appareil ou en ligne).

### Décrire une image avec l'IA

![Décrire le portrait d'une fiche : la demande et les cinq réglages](resource:assets/captures/decrire-image.png)

Sous l'image d'une fiche (un portrait, un lieu…), **Décrire avec l'IA**. Écrivez si vous voulez ce que vous attendez dans **Votre demande**, par exemple « décris juste le visage de la personne » ; laissé vide, l'IA décrit toute l'image. Confirmez ou changez les cinq réglages (style, ton, format, longueur, imiter mon style), puis **Lancer**. Pour une image, « Similaire » donne une description d'environ 130 mots, « 2× plus long » environ 260.

La description s'écrit au fur et à mesure ; retouchez-la si besoin. Choisissez le champ qui la reçoit dans **Mettre la description dans** (un champ comme « Apparence » est proposé d'office, sinon les notes), puis **Ajouter au champ** (à la suite de ce qui y est déjà) ou **Remplacer le champ**. Il faut un modèle qui lit les images : les modèles Gemma 4 conseillés et les services en ligne le font.

### Q&A avec un personnage

Sur une fiche de personnage, **Q&A** ouvre une discussion : le personnage répond à la première personne, d'après sa fiche, vos notes et le manuscrit. **Situation** (facultatif) plante le décor : « le soir, dans son atelier ». Des questions sont proposées pour commencer.

En fermant la fenêtre, choisissez **Enregistrer dans la fiche** ou **Oublier**. Les Q&A gardées apparaissent dans la fiche, sous « Q&A » ; la poubelle en retire une.

### Une fiche par époque

Un personnage change au fil du roman : **Autre époque…** crée une copie de la fiche pour un autre moment, par exemple « Marianne (28 ans) » en 1968 et « Marianne (60 ans) » en 2028. Indiquez l'époque de la fiche actuelle et celle de la nouvelle ; le nom se complète tout seul. Dans la copie, changez l'image et tous les champs librement.

Le champ **Époque** en haut de chaque fiche dit quel moment elle décrit. Les fiches d'un même personnage sont reliées : **Autres époques** permet de passer de l'une à l'autre.

Le bouton **⋮** en haut de la fiche permet de **renommer cette époque** (l'époque et le nom de la fiche changent ensemble) ou de **supprimer cette époque** : la fiche quitte le roman (une copie est gardée dans `elements-supprimes`), les autres époques restent reliées.

**Dans la chronologie** : une époque qui commence par une date (1968, 2028-05, -52…) apparaît sur la frise (« Époque : Marianne (60 ans) »), parmi les dates des fiches. Une époque écrite autrement (« à 60 ans ») n'y apparaît pas. Les dates recopiées d'une époque à l'autre (la naissance, par exemple) ne s'affichent qu'une fois, sur la fiche d'origine ; une date changée dans la copie s'affiche aussi.

## Relations entre fiches

Elles disent qui est quoi pour qui : « sœur de », « habite à », « rival de »…

- **Dans une fiche** : les relations sont dans le **dernier onglet** de la fiche, **Relations** (avec leur nombre entre parenthèses), même si le modèle de fiche n'a pas d'autres onglets (le premier s'appelle alors « Fiche »). **Ajouter une relation** : la nature du lien (des propositions s'affichent en tapant), la fiche concernée et une précision facultative. La relation apparaît aussi dans l'autre fiche, sous « Indiquées dans d'autres fiches » : si le type de relation a un **inverse**, il est utilisé (Alice « parent de » Jean → la fiche de Jean indique « enfant de Alice »).
- **Types de relations** : la liste proposée se modifie dans Réglages → **Types de relations** : pour chaque type, son nom et son inverse (« mentor de » ↔ « élève de » ; pour un lien réciproque, le même mot des deux côtés : « ami de » ↔ « ami de »). **Application** : la liste de tous vos romans ; **Ce roman** : une liste propre à ce roman. On peut toujours taper une relation absente de la liste.
- **Vue d'ensemble** : **Relations**, en bas du panneau de gauche. Un schéma montre les fiches reliées par des flèches, avec la nature du lien ; la liste à côté (ou en dessous sur téléphone) les reprend. Touchez une fiche du schéma pour ne voir que ses relations ; touchez un nom de la liste pour ouvrir la fiche. Le schéma se déplace et s'agrandit avec la souris ou les doigts.
- **Arbre généalogique** : en haut de l'écran Relations, choisissez **Arbre généalogique**. Il est construit à partir des relations familiales : « parent de », « père de », « mère de », « enfant de », « fils de », « fille de » placent les générations les unes sous les autres ; « conjoint de », « époux de », « épouse de », « marié à », « compagnon de »… placent les couples côte à côte. Touchez une fiche de l'arbre pour l'ouvrir.

## Cartes

**Cartes**, en bas du panneau de gauche : des plans de votre monde (un pays, une ville, un bâtiment) avec des repères.

- **Nouvelle carte** : choisissez une image (dessin, plan scanné, carte faite dans un autre logiciel) et donnez un nom. L'image est copiée dans le dossier `medias` du roman.
- **Ajouter un repère** : activez le mode, touchez la carte à l'endroit voulu, puis choisissez la ou les fiches à y placer (un lieu, un personnage…). Le repère porte le nom de la fiche.
- Touchez un **repère** pour ouvrir sa fiche, lui ajouter une **note** ou le **retirer**. La carte s'agrandit et se déplace avec la souris ou les doigts.
- Le menu de la carte permet de la **renommer** ou de la **supprimer**. Les cartes sont rangées dans le dossier `cartes` du roman, donc synchronisées.

## Lexique du roman

**Lexique**, en bas du panneau de gauche : les mots propres à votre roman (noms inventés, termes de votre univers, mots anciens), avec une définition facultative. Les mots du lexique ne sont **plus soulignés** par le correcteur d'orthographe dans ce roman.

- **Ajouter** un mot, le **modifier** ou le **supprimer** ; le champ de recherche filtre la liste.
- **Relever les mots du manuscrit** : liste les mots du manuscrit inconnus du dictionnaire, avec leur nombre d'apparitions (ceux vus au moins deux fois, ou tous avec le filtre). Ajoutez au lexique ceux qui sont voulus ; les autres sont sans doute des fautes.
- Le lexique est rangé dans le fichier `lexique.json` du roman, donc synchronisé.

## Chronologie

**Chronologie**, en bas du panneau de gauche : la frise de l'histoire, dans l'ordre des dates. Elle réunit :

- les **événements**, créés avec **Nouvel événement** (titre, date, fin facultative, personnages et lieux, ce qui se passe) ;
- les **scènes datées** : sous le titre d'une scène, touchez **Dater dans l'histoire** ; le bouton 👤+ à côté lie la scène à des personnages, des lieux, des objets… (voir ci-dessous) ;
- les **dates des fiches** : tout champ de type « Date » ou « Date souple » (par exemple « Naissance »). Les mois et les saisons écrits en lettres sont compris : « printemps 1912 » se place en avril 1912.

**Lier des fiches à une scène** : le bouton 👤+ ouvre une fenêtre avec une **recherche** par nom. En haut, **Cités dans le texte** propose les fiches dont le nom (ou un mot du nom, « Morvan » pour « Alice Morvan ») apparaît dans la scène ; **Lier** les ajoute toutes d'un coup. Dessous, les fiches sont rangées par type, les plus récemment modifiées d'abord. Un petit nombre sur le bouton 👤+ indique combien de fiches citées ne sont pas encore liées. Quand une scène a **plusieurs fiches**, elles sont réunies dans une **liste déroulante** (« 3 fiches ▾ ») : touchez-la pour les voir, la croix en retire une.

Les dates sont du texte libre, bien rangées : `1892-03-14`, `14/03/1892 08h30`, `Jour 3`, `An 12`, ou `-52` (avant l'an 1). En haut de la frise, filtrez par personnage ou lieu.

![La chronologie du roman d'exemple](resource:assets/captures/chronologie.png)

## Objectifs et statistiques

**Objectifs et statistiques**, en bas du panneau de gauche :

- **Objectifs…** : la longueur visée du roman (par exemple 120 000 mots), l'**échéance**, et un objectif pour chaque **séance** (une séance commence à l'ouverture du roman). Graphiarium calcule les **mots à écrire chaque jour** pour tenir l'échéance.
- **Aujourd'hui** : mots écrits (un passage effacé compte en moins), temps passé à écrire, séance en cours, nombre de **jours d'affilée** et total des 7 derniers jours.
- **Calendrier** : les 18 dernières semaines, une case par jour, plus foncée quand vous avez beaucoup écrit ; survolez une case pour le détail.
- **Avancement des scènes** : combien de scènes (et de mots) à chaque statut.

Les objectifs sont rangés dans `objectifs.json` et le journal dans le dossier `journal` du roman (un fichier par appareil) : sur tous vos appareils synchronisés, les chiffres s'additionnent. Vous n'avez jamais de conflit à régler sur le journal : si deux versions se croisent, elles sont fusionnées jour par jour.

## Notes et idées

**Notes et idées**, en bas du panneau de gauche. Tapez une note ou une idée dans le cadre du haut puis **Noter** (ou **Ctrl + Entrée**) ; sur Android, le micro permet de la dicter. Un mot précédé de `#` devient une étiquette (`#intrigue`) : touchez une étiquette pour ne voir que ces idées. Touchez une idée pour la compléter, la supprimer, ou **Créer la scène** dans le chapitre choisi.

![Notes et idées, avec leurs étiquettes](resource:assets/captures/notes.png)

## Analyse

Bouton **Analyse** en bas du panneau de gauche. L'écran a six onglets.

![Analyse → Style](resource:assets/captures/analyse.png)

### Volumes

Nombre de mots ou de signes par chapitre ou par scène, moyenne, chapitre le plus long, part des dialogues, et répartition estimée entre dialogues, action, narration et description.

### Style (sans IA)

Choisissez **Tout le roman** ou un chapitre, puis **Analyser le style**. Le calcul est instantané, sans intelligence artificielle, et fonctionne aussi sur téléphone :

- **Répétitions** : le même mot (ou son pluriel) à moins de 50 mots d'intervalle. Les petits mots (le, dans, avait…) et les noms propres ne comptent pas.
- **Tics de langage** : « soudain », « alors », « sembler », « il y avait », « c'était », « commencer à », les adverbes en -ment… comptés pour 10 000 mots et comparés à une fréquence habituelle. En rouge : au-dessus.
- **Débuts de phrases** : trois phrases de suite ou plus qui commencent par le même mot, et les premiers mots les plus fréquents.
- **Verbes ternes** : être, avoir, faire, mettre, prendre, aller, voir, donner (sans compter les auxiliaires). Les phrases qui en ont trois ou plus sont relevées.
- **Phrases très longues** (40 mots ou plus) et **dialogues sans incise** (6 répliques de suite ou plus sans « dit-il », « répondit-elle »… : le lecteur peut perdre qui parle).
- **Expressions qui reviennent** : groupes de trois mots employés trois fois ou plus.

**Réglages de l'analyse et liste de tics** : distance des répétitions, longueur d'une phrase très longue, nombre de répliques. Dans **Ma liste de tics**, ajoutez les mots ou expressions que vous voulez surveiller (« en effet », « d'ailleurs »…).

**Surligner dans le texte** : après une analyse, et tant que c'est activé, l'éditeur surligne en violet les répétitions proches et souligne en orange pointillé les mots de votre liste de tics. Une pastille **Analyse du style** apparaît en bas de l'éditeur ; sa croix arrête le surlignage. Ce surlignage n'est jamais enregistré dans le texte.

### Lisibilité

L'onglet **Lisibilité** donne l'**indice de Kandel et Moles**, l'adaptation française de l'indice de Flesch : il dépend de la longueur des phrases et du nombre de syllabes par mot. Plus il est haut, plus le texte se lit facilement (au-dessus de 70 : très facile ; 60 à 70 : facile, la plupart des romans ; 50 à 60 : assez difficile ; en dessous : difficile). Une carte résume le roman entier (mots par phrase, syllabes par mot, appréciation) ; le tableau donne l'indice de chaque chapitre, pour repérer ceux qui tranchent avec le reste. C'est un repère, pas une note : un chapitre de réflexion peut être volontairement plus dense.

### Personnages

L'onglet **Personnages** montre **qui apparaît où** : une grille avec une ligne par fiche et une colonne par chapitre, d'autant plus foncée que la fiche y est nommée souvent (le nom, le prénom seul ou le nom de famille seul sont reconnus, sans tenir compte des accents). La liste au-dessus choisit le type de fiches (personnages, lieux…). Les **absences longues** sont signalées : un personnage qui disparaît pendant plusieurs chapitres d'affilée. Enfin, si vos fiches de scène indiquent le **point de vue**, des barres montrent combien de scènes et de mots sont racontés par chaque personnage.

### Relecture par l'IA

Choisissez une relecture :

1. **Structure et objectifs** : le chapitre tient-il ses objectifs (les cadres au-dessus du texte), quelle tension, cohérence des dates.
2. **Personnages et voix** : réactions qui contredisent la fiche ou l'époque, dialogues trop lisses, personnages qui parlent tous pareil.
3. **Rythme** : temps morts, enchaînement des scènes, fin de chapitre.
4. **Univers et cohérence** : contradictions avec les fiches (apparence, lieux, distances, dates), manque d'ancrage sensoriel.
5. **Analyse complète** : les quatre en un seul passage.
6. **Fils narratifs** : questions ouvertes, promesses ou objets jamais repris (avec les résumés des chapitres suivants, s'ils existent).

Puis **sur quoi** : **un chapitre** (par défaut), **chaque chapitre l'un après l'autre**, ou **tout le roman d'un seul tenant**. Ce dernier choix n'est possible que si le roman tient dans la mémoire de lecture du modèle (indiquée à côté). Avec un modèle sur l'appareil, c'est rarement le cas pour un roman entier : utilisez alors une IA en ligne à grande mémoire (Réglages → Assistant IA → En ligne).

### Les remarques

Chaque remarque (du style ou de l'IA) est rangée par catégorie, avec le passage concerné :

- la **cible** ouvre la scène et sélectionne le passage ;
- la **case** marque la remarque comme traitée (**Masquer les traitées** pour ne voir que le reste) ;
- le bouton **Notes et idées** y copie la remarque, avec l'étiquette `#analyse` ;
- **Exporter** l'enregistre en Markdown, **Copier** la met dans le presse-papiers.

### Historique

Chaque analyse est **conservée par défaut**, datée, dans le dossier `analyse/historique` du roman. Décochez **Conserver l'analyse (datée)** avant de lancer pour ne pas la garder, ou touchez **Ne pas conserver** ensuite. L'onglet **Historique** liste les analyses conservées ; pour l'analyse du style, l'écart avec la précédente analyse de la même partie du roman montre la progression (en vert : moins de remarques). La corbeille supprime une analyse ; **Supprimer toutes les analyses** les efface toutes (avec l'audit de cohérence de l'assistant IA), sans toucher au texte.

## Assistant IA

Une intelligence artificielle qui reformule, corrige, développe, résume et relit. En haut de Réglages → **Assistant IA**, choisissez où elle travaille :

- **Sur cet appareil** : votre texte n'est jamais envoyé sur Internet. Il faut seulement télécharger un modèle une fois.
- **En ligne** : un service sur Internet fait le travail (voir « IA en ligne » plus bas).

### Installer un modèle

Réglages → **Assistant IA**. L'écran indique la mémoire de votre appareil et, pour chaque modèle, la mémoire nécessaire (vert : à l'aise ; orange : juste ; rouge : trop lourd).

- **Modèles conseillés** : Gemma 4 de Google (licence libre Apache 2.0), en trois tailles. *Léger* pour 8 Go de mémoire, *Standard* (le bon compromis), *Grand* pour 16 Go et plus. Tous savent lire les images. Touchez **Télécharger** (de 3 à 7,5 Go). L'avancement (pourcentage, vitesse, temps restant) s'affiche en haut de l'onglet, sur l'écran d'accueil et dans l'Assistant IA ; vous pouvez continuer à écrire pendant ce temps. Un téléchargement interrompu reprend où il s'était arrêté.
- **Chercher sur Hugging Face** : n'importe quel modèle au format GGUF (Mistral, Qwen, Llama…). Choisissez un dépôt, puis un fichier : *Q4* est le bon compromis, *Q8* plus fidèle mais deux fois plus lourd. Les modèles trop lourds ou d'une famille que le moteur ne connaît pas ne peuvent pas être téléchargés.
- **Importer un modèle (.gguf)** : un fichier déjà présent sur votre appareil, avec éventuellement son fichier de projection d'images (*mmproj*). Pour un modèle **découpé en plusieurs fichiers** (`…-00001-of-00002.gguf`, `…-00002-of-00002.gguf`), choisissez le premier : les autres doivent être dans le même dossier. Graphiarium lit l'en-tête du fichier avant de l'accepter : si la **famille du modèle** (par exemple `qwen4moe`) n'est pas encore connue de son moteur, ou s'il manque un morceau, un message l'explique au lieu de laisser l'application se fermer. Un modèle qui fonctionne dans LM Studio peut être refusé ici : LM Studio utilise souvent une version plus récente du moteur llama.cpp. Une projection d'images d'un type inconnu est simplement ignorée (le modèle marche, sans lire les images).
- **Si Graphiarium s'est fermé pendant l'IA** : au lancement suivant, l'IA ne réessaie pas ce modèle d'elle-même : elle indique que l'application s'est fermée pendant que le modèle se chargeait (ou rédigeait une réponse). Choisissez un autre modèle, ou touchez **Utiliser** sur ce modèle pour réessayer.
- **Modèles sur le disque** : tous les fichiers de modèles présents sur l'appareil, avec leur taille, y compris les téléchargements interrompus. La corbeille 🗑 supprime un fichier pour libérer de la place ; **Ouvrir le dossier** (sur ordinateur) montre où ils sont rangés : dans les données de l'application, jamais avec les romans, donc jamais synchronisés. Sous Linux : `~/.local/share/com.atelierroman.atelier_roman/modeles-ia/` (et `dictee/` pour Whisper).
- **Mémoire de lecture** : la quantité de texte que l'IA lit d'un coup. *Prudent* (4 000 jetons) suffit pour reformuler ; *Large* ou *Très large* pour résumer des chapitres entiers, si la mémoire de l'appareil le permet.

### IA en ligne

Choisissez **En ligne**, puis le **service** : Mistral AI (français, serveurs en Europe), Anthropic (Claude), OpenAI (ChatGPT), Google Gemini, OpenRouter, un serveur **Ollama** sur un autre ordinateur, ou toute adresse compatible OpenAI.

1. Créez une **clé d'accès** sur le site du service (bouton « Créer une clé sur le site du service ») et collez-la. Elle est rangée sur cet appareil seulement, jamais avec les romans.
2. **Choisir dans la liste** affiche les modèles proposés par le service ; choisissez-en un.
3. **Tester** envoie une courte question pour vérifier que tout fonctionne.

Attention : en ligne, le passage ou le chapitre traité est envoyé au service choisi, et la plupart des services sont payants à l'usage. Revenez à **Sur cet appareil** à tout moment.

### Dans l'éditeur

Sous le texte, **Synonymes** propose une liste de synonymes pour le mot ou l'expression sélectionné (ou pour le mot sous le curseur), adaptés à la phrase : touchez-en un, retouchez-le si besoin, puis **Remplacer** (ou **Copier**, **Recommencer**, **Fermer**).

**Reformuler**, **Corriger** et **Développer** travaillent sur la sélection, ou sur le paragraphe du curseur s'il n'y a pas de sélection.

Avant de lancer **Reformuler** ou **Développer**, la fenêtre montre les cinq réglages de la demande : **Style**, **Ton**, **Format**, c'est-à-dire la forme (inchangée, en dialogue, en narration), **Longueur** par rapport au passage (3× moins long, 2× moins long, 1,5× moins long, similaire, 1,5× plus long, 2× plus long, 3× plus long) et **Imiter mon style** (l'IA reçoit des extraits de votre manuscrit comme modèle). Gardez-les ou changez-les, puis **Lancer**. Avec **Proposer ces choix la prochaine fois** coché, vos choix deviennent ceux proposés par défaut ; sinon ils ne valent que pour cette demande. Les choix de départ se règlent dans Réglages → Assistant IA.

La proposition s'écrit au fur et à mesure ; vous pouvez la retoucher, puis **Remplacer** le passage ou **Insérer après**. **Modifier les réglages** revient aux cinq réglages, **Recommencer** relance avec les mêmes. **Corriger** se lance tout de suite : il ne touche qu'aux fautes.

En bas à droite, le nombre de pages estimé de la scène et du livre, au format choisi dans Réglages → Impression.

### Résumés, moments clés, cohérence

**Assistant IA**, en bas du panneau de gauche :

- **Générer les résumés** : un résumé par chapitre (longueur maximale réglable), enregistré avec le chapitre.
- **Identifier les moments clés** : les moments forts de chaque chapitre (nombre réglable).
- **Audit de cohérence** : chaque chapitre est comparé à sa *description* et à ses *objectifs* (les cadres au-dessus du texte), puis le roman entier d'un chapitre à l'autre (chronologie, personnages, intrigues). Le rapport est gardé dans `analyse/audit-coherence.md`.
- **Synopsis, pitch et 4e de couverture** : à partir des résumés des chapitres (ceux qui manquent sont faits d'abord), l'IA rédige un **synopsis** pour un éditeur (500 à 800 mots, fin comprise), **trois pitchs** d'une phrase et **deux textes de quatrième de couverture**. Le tout est gardé dans `analyse/presentation.md` ; le bouton **Copier** le copie.

Les chapitres trop longs pour la mémoire de lecture sont lus en plusieurs fois. Sans carte graphique, comptez de quelques secondes à quelques minutes par chapitre selon le modèle.

### Consignes de l'IA

Chaque action de l'assistant envoie à l'IA une **consigne** faite de deux textes : le **rôle** donné à l'IA (« Tu es un assistant d'écriture pour un romancier francophone… ») et la **demande** (« Reformule ce passage dans un style {style}, sur un ton {ton}… »). Réglages → **Assistant IA** → **Voir et modifier les consignes** les montre toutes, et permet de les réécrire.

- **Variables** : les mots entre accolades sont remplacés au moment de l'envoi. Les cinq réglages de rédaction en sont : `{style}` et `{ton}` (en minuscules, par exemple « poétique », « tendu »), `{format}` (une phrase, vide pour « Inchangée »), `{longueur}` (une phrase qui donne le nombre de mots voulu), `{extraits_style}` (des extraits de votre manuscrit si **Imiter mon style** est coché, vide sinon). Il y a aussi `{passage}` (le texte à traiter), `{mots}`, `{mots_cible}`, `{contexte}` (ce qui précède, pour Développer) et d'autres selon l'action. Touchez une variable pour l'insérer à la position du curseur ; passez dessus pour voir ce qu'elle contient.
- **Parties facultatives** : `[[ … ]]` disparaît si une variable qu'il contient est vide. Par exemple `[[ {format}]]` n'ajoute rien quand le format est « Inchangée ». `[[ A || B ]]` donne A si ses variables ont une valeur, sinon B.
- **Avertissements** : si la demande ne contient plus `{passage}`, l'IA ne recevrait pas votre texte ; l'écran le signale et n'enregistre pas. Une variable mal écrite est signalée aussi.
- **Aperçu** : sous la consigne, l'aperçu montre exactement ce que l'IA recevra, rempli avec un passage d'essai (collez-y un paragraphe de votre roman) et les cinq réglages choisis juste au-dessus. Rien n'est envoyé.
- **Revenir aux consignes par défaut** : une consigne modifiée est marquée d'un point. Le bouton ↺ la rétablit, une par une, et le menu ⋮ → **Tout rétablir** les rétablit toutes. Le bouton ⇄ **Comparer** montre votre version à côté de celle de Graphiarium : ce qui a été retiré est barré en rouge, ce qui a été ajouté est surligné en vert.
- **Tous mes romans ou ce roman** : en haut de l'écran, **Tous mes romans** règle les consignes de tous vos romans, **Ce roman** celles du roman ouvert seulement (un roman jeunesse, un polar…). Une consigne du roman passe avant celle de tous les romans ; la rétablir redonne celle de tous les romans.
- **Mes actions** : **Nouvelle action** crée votre propre bouton, par exemple « Passer au présent » ou « Rendre plus oral », avec sa consigne. Il apparaît dans l'éditeur, dans le menu **Mes actions** (sur téléphone : dans le cercle « IA »), et s'applique comme Reformuler à la sélection ou au paragraphe du curseur. **Proposer les cinq réglages avant de lancer** fait apparaître style, ton, format, longueur et imiter mon style, comme pour Reformuler.
- **Exporter et importer** : menu ⋮ → **Exporter ces consignes** les enregistre dans un fichier `.json` (sur Android, dans le dossier `_consignes-ia` de vos romans), **Importer des consignes** les reprend.

Les consignes de tous vos romans sont rangées dans le dossier des romans (`_consignes-ia/consignes.json`) et celles d'un roman dans le roman (`consignes-ia.json`) : elles suivent la synchronisation, et vous les retrouvez sur tous vos appareils. Les actions dont Graphiarium lit la réponse d'une façon précise (Synonymes : un par ligne ; Moments clés : une ligne par moment ; Quatrième de couverture : textes séparés par « *** ») le rappellent dans leur écran : gardez cette forme de réponse dans la demande.

### Importer un texte ou une image

Le bouton **+** de *Manuscrit* (nouveau chapitre) ou d'un chapitre (nouvelle scène) propose aussi :

- **Importer un texte** : un fichier .txt ou .md, repris tel quel.
- **Importer avec corrections** : le même import, mais le texte est nettoyé au passage selon les corrections typographiques cochées dans **Réglages → Écriture → Typographie fine** (« Corriger automatiquement ») : apostrophes courbes, guillemets de dialogue (" devient « ou »), espaces en trop (doubles espaces, espaces et tabulations en début et en fin de ligne), espaces insécables devant ; : ! ? » et après «. Pour un fichier .txt, chaque ligne devient un paragraphe (un fichier .md garde sa mise en forme Markdown). Un message indique combien de caractères ont été corrigés.
- **Coller avec corrections** : même nettoyage (une ligne = un paragraphe), pour le texte copié dans le presse-papiers (depuis un traitement de texte, un courriel, une page web…) ; Graphiarium demande le titre du chapitre ou de la scène créé.
- **Importer depuis une image** : choisissez une ou plusieurs photos de pages, manuscrites ou imprimées ; l'IA les recopie, vous relisez et corrigez, puis **Créer la scène**. Il faut un modèle qui lit les images.

### Importer un manuscrit

**Importer un manuscrit…**, sur l'écran de démarrage, crée un nouveau roman à partir d'un fichier Word (.docx), LibreOffice (.odt) ou Markdown (.md). Un écran d'aperçu montre, à gauche, les réglages de l'import et, à droite (en dessous sur téléphone), le plan trouvé avec le début de chaque morceau et son nombre de mots.

![L'aperçu avant import : réglages à gauche, plan trouvé à droite](resource:assets/captures/import-apercu.png)

- **Titre du roman** : repris du style « Titre » du document, d'un titre unique au-dessus des chapitres, ou du nom du fichier.
- **Structure du roman** : une de vos structures (Chapitre > Scène, Chapitre seul, Livre > Chapitre > Scène…). Graphiarium propose celle qui colle au document. Avec *Chapitre seul*, les scènes trouvées sont réunies dans leur chapitre, séparées par ⁂. Les parties (« Partie II », titres au-dessus des chapitres) deviennent des regroupements si la structure en a, sinon leur titre est ignoré.
- **Découper automatiquement** : chapitres et scènes d'après, dans l'ordre : les styles de titre (« Titre 1 », « Titre 2 »…, le niveau utilisé au moins deux fois sert de chapitre) ; sinon les lignes « Chapitre 3 », « CHAPITRE III », « 3. », « III », « Prologue », « Partie II », les lignes courtes en majuscules ; sinon les sauts de page. Une ligne « CHAPITRE III » suivie d'une ligne courte prend celle-ci pour titre. Les séparateurs ⁂, `***`, `* * *`, `#`, `~` coupent les scènes. Le numéro écrit dans un titre (« Chapitre 3 – La tempête ») est retiré : Graphiarium numérote lui-même. Décoché : tout le texte va dans un seul chapitre.
- **Nettoyer la typographie** : les corrections cochées dans **Réglages → Écriture → Typographie fine** (apostrophes courbes, guillemets de dialogue, espaces en trop, espaces insécables) sont appliquées au texte et aux titres.
- **Hors récit** : un prologue, un épilogue, une dédicace, des remerciements, une préface ou une postface sont classés hors récit (ni numérotés, ni comptés). Le menu de l'élément les remet dans le récit.
- **Corriger le plan** : touchez un élément pour le renommer. Son menu permet de le **réunir au morceau précédent**, de **couper ailleurs** (vous touchez le paragraphe qui commencera la nouvelle scène ou le nouveau chapitre ; pour un chapitre, une ligne courte devient son titre), de **changer son niveau** (chapitre, scène, regroupement) ou de le classer hors récit.
- **Ce qui est gardé** : gras, italique, souligné, barré ; les **images** (rangées dans le dossier `medias` du roman) ; les **notes de bas de page** et de fin, qui deviennent des notes Graphiarium ; les **commentaires** Word et LibreOffice, qui deviennent des commentaires en marge sur le même passage.

**Importer** crée le roman et l'ouvre. Les scènes importées prennent le statut qui suit « À écrire » (Premier jet par défaut).

### Import avec IA

Dans un roman déjà commencé, le bouton **+** de *Manuscrit* (nouveaux chapitres, à la fin) ou d'un chapitre (nouvelles scènes, à la fin du chapitre) propose **Import avec IA** : un fichier Word, LibreOffice ou Markdown est ajouté au roman.

- Le document est d'abord découpé comme ci-dessus (titres, lignes « Chapitre… », séparateurs). Ses regroupements ne sont pas repris : ses chapitres s'ajoutent à la fin du manuscrit, ou ses morceaux deviennent des scènes du chapitre choisi.
- Si le roman a des scènes, l'IA propose ensuite des **coupures de scènes** dans les chapitres qui n'en ont pas (aux changements de lieu, de moment ou de personnage-narrateur), avec un titre court pour chaque scène. Un long chapitre est lu en plusieurs parties.
- L'IA **repère les personnages et les lieux** nommés qui n'ont pas encore de fiche. Cochez ceux à créer : leur description va dans les notes de la fiche.
- Rien n'est appliqué sans vous : le plan proposé se corrige comme pour *Importer un manuscrit* (renommer, réunir, couper ailleurs, changer de niveau). **Arrêter** interrompt l'IA et garde ce qu'elle a déjà proposé.
- Sans modèle IA prêt (Réglages → Assistant IA), l'import se fait quand même, d'après les titres et les séparateurs du document seulement, sans fiches.

![Import avec IA dans un roman existant](resource:assets/captures/import-ia.png)

## Exporter le livre

**Exporter le livre**, en bas du panneau de gauche : tout le manuscrit, chapitre par chapitre, en un seul fichier.

- **PDF** : mis en pages au format du livre (poche, roman, A5…), prêt à imprimer ou à envoyer. Page de titre, chaque chapitre sur une nouvelle page, numéros de page. Le PDF est **conforme PDF/A-2b** (norme d'archivage demandée par de nombreux imprimeurs et plateformes), en qualité **standard (publication en ligne et impression)** et non « taille minimale » : les **polices sont incorporées** (seulement les caractères employés), les images gardent leur **pleine résolution**, et le profil de couleur sRGB est inclus. Les caractères absents de la police du livre (lettres stylées, symboles ★ ✓…) sont pris dans des polices de secours (Noto), incorporées elles aussi.
- **Word (DOCX)** : pour Microsoft Word, Google Docs, ou un éditeur qui demande un .docx.
- **LibreOffice (ODT)** : le format libre de LibreOffice Writer.
- **ePub** : livre numérique pour liseuse, avec table des matières et notes cliquables.
- **Markdown** : texte brut ; les images sont copiées dans un dossier `images` à côté du fichier.

Options de la fenêtre d'export :

- **Sommaire** : *Aucun*, *Au début* (après la page de titre) ou *À la fin*. Il liste les parties (tomes, livres…) et les chapitres, **avec leur numéro de page** en PDF, Word et LibreOffice. En ePub, la liseuse affiche sa propre table des matières ; le sommaire est en plus placé dans le livre au début ou à la fin. En Word, le sommaire est un vrai champ « Table des matières » : si Word demande de **mettre à jour les champs**, répondez Oui pour recalculer les pages (dans LibreOffice : Outils → Mettre à jour → Tout mettre à jour). Les numéros d'origine sont calculés par Graphiarium d'après la mise en pages, ils peuvent différer d'une page si la police n'est pas la même.
- **Notes** : *En bas de page*, *À la fin de chaque chapitre* (numérotées à partir de 1 dans chaque chapitre) ou *À la fin du livre*. En Word et LibreOffice, ce sont de vraies notes de bas de page ou de fin ; en ePub, l'appel de note est un lien qui ouvre la note.
- **Chapitres sur une belle page** (PDF, Word, LibreOffice) : chaque chapitre, et chaque partie, commence sur une page de droite (impaire), comme dans les livres imprimés ; une page blanche est ajoutée si besoin. Désactivé par défaut.

- **Manuscrit pour éditeur** (PDF, Word, LibreOffice) : la présentation attendue par les maisons d'édition, à la place de la mise en pages du livre : A4, police Times (Liberation Serif) en corps 12, **double interligne**, texte aligné à gauche avec alinéas, sans césure ni lettrine, pages numérotées. La page de garde porte le titre, votre nom, vos **coordonnées** (champ qui apparaît quand l'option est cochée, retenu pour la prochaine fois) et le **nombre de signes** (espaces comprises) et de **feuillets** de 1 500 signes.

Le nom d'auteur saisi apparaît sur la page de titre. La présentation du livre (police, corps, interligne, format, marges, alignement, césure, alinéa, titres de chapitre, lettrine, belle page) est celle de Réglages → **Impression** ; le lien **Modifier** de la fenêtre d'export y mène. Les images liées aux fiches sont reprises avec leur légende. Sur Android, le fichier est rangé dans le dossier `exports` du roman.

## Synchronisation avec un cloud

Elle copie vos romans dans un dossier de votre cloud et récupère ce que vous avez écrit sur un autre appareil. Deux possibilités, dans Réglages → **Sauvegarde** :

- **Nextcloud** : il suffit de l'adresse du site.
- **Autre cloud WebDAV** : tout service qui propose le WebDAV, par exemple pCloud (`https://webdav.pcloud.com`, ou `https://ewebdav.pcloud.com` pour un compte européen), Koofr (`https://app.koofr.net/dav/Koofr`, avec un mot de passe créé dans Koofr → Préférences → Mots de passe), kDrive d'Infomaniak, ownCloud ou un NAS Synology. Donnez l'**adresse WebDAV** indiquée dans l'aide du service, votre identifiant et votre mot de passe. Google Drive, OneDrive et Dropbox ne proposent pas le WebDAV.

Pendant une synchronisation lancée depuis l'écran d'accueil (bouton **Synchroniser**), une barre sous le titre montre l'avancement, fichier par fichier.

Avec Nextcloud :

1. Dans Nextcloud (navigateur) : votre avatar → **Paramètres personnels** → **Sécurité** → section **Appareils & sessions** : tapez `Graphiarium`, puis **Créer un nouveau mot de passe d'application**. Copiez l'identifiant et le mot de passe affichés.
2. Dans Graphiarium : Réglages → **Sauvegarde** : activez la synchronisation, choisissez **Nextcloud**, puis remplissez l'adresse du serveur (`https://…`), l'identifiant, le mot de passe d'application et le dossier. Touchez **Tester la connexion**.
3. Faites la même chose sur chaque appareil, avec le même dossier.

La synchronisation se fait à l'ouverture : une fenêtre montre son **avancement** (« Fichier 120 sur 450 ») et vous ne pouvez commencer à travailler qu'une fois qu'elle est finie. Vous partez donc toujours de la dernière version envoyée par vos autres appareils. Sans Internet, la fenêtre le dit : **Réessayer**, ou **Travailler sans synchroniser** (vos modifications partiront à la prochaine synchronisation, et rien ne sera écrasé). Elle se fait aussi **en quittant le logiciel** (sur Android : dès que vous changez d'application) et avec le bouton **Synchroniser**. Réglages → Sauvegarde → **Synchroniser aussi en revenant à l'accueil** (désactivé par défaut) la lance en plus à chaque retour à la liste des romans, après les réglages ouverts depuis l'accueil et après les actions sur un roman (renommer, restaurer…). Les dossiers de chapitres restés vides après un renommage ou une suppression sont retirés, ici et sur le cloud ; les restes plus anciens disparaissent au premier appui sur **Synchroniser**. **Rien n'est jamais écrasé** : si un fichier a été modifié sur deux appareils, les deux versions sont gardées. La plus récente garde son nom, l'autre devient une copie « (conflit …) ». Sur un appareil qui se synchronise pour la première fois (nouvelle tablette, par exemple), c'est toujours la version du cloud qui garde le nom.

**Vérification rapide.** À chaque synchronisation, Graphiarium laisse sur le cloud un petit fichier « dernière synchronisation » : l'appareil qui l'a faite, l'heure, et une empreinte de tout le contenu. La fois suivante, il lit d'abord ce seul fichier : si l'empreinte est celle que cet appareil a laissée (ou trouvée) la dernière fois, le cloud n'a pas changé depuis. Graphiarium ne relit alors pas la liste de tous les fichiers du cloud : il envoie seulement ce que vous avez modifié ici, et si rien n'a changé, la synchronisation est immédiate (« À jour (rien n'a changé) »). L'heure n'est là que pour vous informer, car les horloges des appareils peuvent différer : c'est l'empreinte qui fait foi. Réglages → **Sauvegarde** indique le nom de cet appareil et le dernier appareil qui a modifié le cloud.

Si un autre appareil a modifié le cloud, Graphiarium lit son **manifeste**, un second petit fichier qui donne l'empreinte de chaque fichier du cloud. Il ne télécharge alors que les fichiers qui ont vraiment changé, et ne supprime que ceux qui ont été supprimés ailleurs. De votre côté, un fichier n'est relu pour calculer son empreinte que si sa taille ou sa date ont changé depuis la dernière synchronisation. La comparaison se fait toujours entre trois états : cet appareil, le cloud et la dernière synchronisation. C'est ce qui permet de savoir qui a modifié quoi, de repérer un vrai conflit et de ne jamais faire revenir un fichier supprimé.

**Vitesse.** Avec Nextcloud, la liste de tous les fichiers du cloud est lue en **une seule requête** (une recherche), au lieu d'une requête par dossier ; les autres serveurs WebDAV qui le permettent la donnent aussi d'un coup, et pour les autres Graphiarium revient à la lecture dossier par dossier. Avant de supprimer ou de renvoyer un fichier absent de cette liste, Graphiarium vérifie dans son dossier qu'il manque vraiment. Les fichiers sont téléchargés et envoyés **cinq à la fois**, et l'étiquette que le serveur donne à chaque fichier reçu ou envoyé est retenue : il n'est plus nécessaire de relire la liste du cloud après un envoi, ni de retélécharger un fichier pour savoir s'il a changé.

Le bouton **Synchroniser** fait toujours une vérification complète. Utilisez-le si vous avez modifié des fichiers du cloud sans passer par Graphiarium (dans le site de Nextcloud, par exemple) : la vérification rapide ne les verrait pas. Pensez aussi à installer la même version de Graphiarium sur tous vos appareils.

Pour régler un conflit, cliquez sur **Conflits à régler** dans le panneau de gauche (ou sur **Comparer et choisir**, dans le bandeau rouge d'une copie ouverte). Les deux versions s'affichent côte à côte, avec les passages qui diffèrent surlignés : cliquez sur **Garder cette version** sous celle que vous voulez. L'autre n'est pas effacée : elle est rangée dans le dossier de l'application (`versions-ecartees`), hors synchronisation.

## Réglages

Bouton ⚙ en bas du panneau de gauche, ou en bas à gauche de l'accueil.

Ouverts depuis un roman, les réglages commencent par l'onglet **Ce roman** : ce qui est propre au roman ouvert (sa **structure**, son dossier).

Ce qui touche **au manuscrit** est rangé dans le dossier du roman et suit donc la synchronisation sur tous vos appareils : sa structure, ses **réglages d'impression** (fichier `reglages-impression.json`), ses **modèles de fiches** et ses **types de relations** (dossier `modeles`). Dans les onglets **Impression**, **Modèles de fiches** et **Types de relations**, un sélecteur **Ce roman / Application** montre l'un ou l'autre : **Application** règle ce que reçoivent les nouveaux romans, **Ce roman** ne change que le roman ouvert. Ce qui touche **à l'appareil** (apparence à l'écran, correcteurs, dictée, dossier, compte cloud) reste propre à chaque appareil.

La typographie **à l'écran** et celle **du livre imprimé** sont réglées séparément : l'une ne change jamais l'autre, et le texte reste le même (avec ses apostrophes ’ et ses espaces insécables).

- **Apparence** : la typographie à l'écran (police, taille et interligne de l'éditeur et du mode concentration, largeur de la colonne de texte, défilement « machine à écrire », avec un exemple) ; thème clair, sombre ou celui du système ; interface automatique, compacte ou complète ; couleurs du fond et de la page ; taille de l'interface. Le bouton **Aa** de la barre de l'éditeur ouvre cet onglet.
- **Écriture** : structure des nouveaux romans (voir « Livres, chapitres et scènes ») ; correcteurs d'orthographe et de grammaire ; typographie fine ; dictée ; lecture à voix haute (vitesse, voix).
- **Impression** : la typographie du livre, pour l'aperçu du livre et les exports : police du livre, corps et interligne, format et marges, alignement, alinéa, **césure** (Word, LibreOffice, ePub), titre des chapitres (« Chapitre 1 » puis le titre, le titre seul, ou « Chapitre 1 » seul ; avec « Le titre seul », le haut de l'éditeur affiche aussi le titre tel que vous l'avez écrit, sans numéro), **lettrine** (grande initiale au début de chaque chapitre : sur trois lignes en Word, LibreOffice et ePub, agrandie sur la première ligne dans le PDF et l'aperçu ; après un exergue, elle va au premier paragraphe), et chapitres sur une belle page. Un exemple montre le résultat. Ouvert depuis un roman, l'onglet règle **ce roman** ; le bouton **Reprendre les réglages de l'application** remplace ses réglages par ceux de l'application. Un roman créé avant la version 0.28 reçoit, à sa première ouverture, une copie des réglages de l'application.
  - **Police absente** : si la police du livre n'est pas installée sur l'appareil (un roman commencé sur un autre ordinateur, par exemple), un avertissement rouge s'affiche sous le choix de police et dans la fenêtre d'export. L'aperçu et le PDF utilisent alors PT Serif, livrée avec Graphiarium ; Word, LibreOffice et ePub gardent le nom de la police, que le lecteur remplacera s'il ne l'a pas.
- **Univers** : ce qu'affichent les cartes de la vue Univers, et leur taille.
- **Sauvegarde** : dossier des romans (sous Windows, par défaut `Documents\Romans` sur le PC, jamais dans OneDrive sans le demander ; « Changer… » choisit n'importe quel dossier), sauvegarde automatique et sa fréquence, synchronisation (Nextcloud ou WebDAV), et **Données de l'application** (voir « Désinstaller »).
- **Modèles de fiches** : voir « Fiches et Univers ».
- **Types de relations** : voir « Relations entre fiches ».

![Réglages → Impression : la typographie du livre](resource:assets/captures/reglages-impression.png)

## Raccourcis clavier

Sur Windows et Linux, **Ctrl** est la touche Contrôle et **Maj** la touche Majuscule (⇧).

### Édition (les raccourcis habituels)

| Touches | Action |
| --- | --- |
| Ctrl + Z | Annuler |
| Ctrl + Y, ou Ctrl + Maj + Z | Rétablir |
| Ctrl + X | Couper |
| Ctrl + C | Copier |
| Ctrl + V | Coller |
| Ctrl + A | Tout sélectionner |
| Double clic / triple clic | Sélectionner le mot / le paragraphe |
| Ctrl + S | Enregistrer (la sauvegarde automatique le fait aussi) |
| Ctrl + ← / Ctrl + → | Mot précédent / mot suivant |
| Origine / Fin | Début / fin de la ligne |
| Ctrl + Origine / Ctrl + Fin | Début / fin de la scène |
| Maj + flèches (ou Maj + Origine, Fin…) | Étendre la sélection |
| Ctrl + Maj + ← / → | Sélectionner mot par mot |
| Ctrl + Retour arrière / Ctrl + Suppr | Effacer le mot précédent / suivant |

### Mise en forme

| Touches | Action |
| --- | --- |
| Ctrl + B | Gras |
| Ctrl + I | Italique |
| Ctrl + U | Souligné |
| Ctrl + Maj + X | Barré |
| Ctrl + L / Ctrl + E / Ctrl + R / Ctrl + J | Aligner à gauche / centrer / aligner à droite / justifier |
| Ctrl + Alt + 1, 2 ou 3 | Titre 1, 2 ou 3 (clavier AZERTY : Ctrl + Alt + & é ") |
| Ctrl + Alt + 0 | Paragraphe normal (AZERTY : Ctrl + Alt + à) |
| Ctrl + Maj + Q | Citation |
| Ctrl + Maj + 7 / Ctrl + Maj + 8 | Liste numérotée / liste à puces |
| Ctrl + Espace | Effacer la mise en forme |
| Ctrl + Maj + C | Caractères spéciaux (majuscules accentuées, symboles, styles de lettres) |

### Rechercher

| Touches | Action |
| --- | --- |
| Ctrl + F | Rechercher (dans la scène ou dans tout le manuscrit, selon votre dernier choix « Scène / Manuscrit ») |
| Ctrl + H | Rechercher et remplacer (même choix) |
| Ctrl + Maj + F | Rechercher dans tout le manuscrit (toujours) |
| Entrée / Maj + Entrée | Occurrence suivante / précédente |
| Échap | Fermer la recherche |

### Roman et affichage

| Touches | Action |
| --- | --- |
| Ctrl + N | Nouvelle scène dans le chapitre en cours (nouveau chapitre si le roman n'a pas de scènes) |
| Ctrl + P | Aperçu du livre (mis en pages) |
| Ctrl + plus / Ctrl + moins | Agrandir / réduire le texte de l'éditeur |
| Ctrl + 0 | Taille du texte par défaut (AZERTY : Ctrl + à) |
| F11 | Mode concentration ; Échap pour en sortir |
| Échap | Quitter l'aperçu |
| Ctrl + Entrée | Noter une idée (dans Notes et idées) |
| Clic droit sur un mot souligné | Corrections proposées (orthographe et grammaire) |

## Images

Quand vous choisissez une image (portrait d'une fiche, image dans le texte), elle est copiée dans le dossier `medias` du roman. Si la même image y est déjà, elle est réutilisée au lieu d'être copiée une nouvelle fois.

Pour faire le ménage : dans la liste des romans, menu **⋮** du roman → **Retirer les images inutilisées…**. L'application montre les images qu'aucune scène ni aucune fiche n'utilise ; **Retirer** les range dans le dossier de l'application (`images-retirees`), d'où vous pouvez encore les récupérer.

## Désinstaller

Désinstaller le logiciel **ne supprime ni vos romans ni les données de l'application** : modèles d'IA et de dictée (plusieurs gigaoctets parfois), réglages, compte du cloud, clés des IA en ligne, corbeille (le dictionnaire personnel, lui, est rangé avec vos romans). Pour faire place nette, **avant** de désinstaller :

1. Réglages → **Sauvegarde** → **Données de l'application**. Chaque catégorie affiche la place qu'elle occupe et peut être supprimée seule (la poubelle à droite).
2. **Tout supprimer avant de désinstaller** efface tout ce dossier d'un coup. Vos romans ne sont **jamais** touchés : ils restent dans leur dossier (Réglages → Sauvegarde → Dossier des romans).
3. Désinstallez ensuite le logiciel comme d'habitude (sous Ubuntu : `sudo apt remove graphiarium`).

![Les données de l'application](resource:assets/captures/donnees.png)

Sur Android, cela dépend du dossier des romans (Réglages → Sauvegarde) : dans **Documents/Graphiarium**, ils restent sur l'appareil après la désinstallation ; **dans l'application**, la désinstallation les efface : synchronisez-les avec votre cloud ou exportez-les d'abord. Android ne restaure pas les données de Graphiarium à la réinstallation : vous repassez par l'écran de premier lancement.
