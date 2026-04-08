# Bugfix Requirements Document

## Introduction

Cinq bugs critiques affectent le système audio/navigation de l'application Pék. Ces bugs dégradent fortement l'expérience utilisateur : écran noir bloquant au lancement d'un audio, fermeture accidentelle de la Pensée entière lors du retour arrière, désynchronisation de l'état audio entre la liste et la navigation plein écran, impossibilité de swiper jusqu'au dernier média d'un album hybride, et déclenchements intempestifs de l'authentification biométrique lors de la navigation interne.

---

## Bug Analysis

### Current Behavior (Defect)

**Bug 1 — "Trou Noir" (Chargement Bloquant)**

1.1 WHEN l'utilisateur lance la lecture d'un audio depuis la liste THEN le système bloque le thread UI et affiche un écran noir avec un chargement infini, même si le son est audible en arrière-plan

1.2 WHEN le chargement audio est en cours THEN le système empêche l'utilisateur de swiper vers le média suivant dans le PageView

**Bug 2 — "Pop Scope" (Fermeture de la Pensée)**

2.1 WHEN l'utilisateur tente de quitter la navigation plein écran (galerie ou lecteur audio) THEN le système ferme toute la Pensée (page parente) au lieu de revenir simplement à la liste des échantillons

**Bug 3 — Synchronisation et Instance Unique**

3.1 WHEN l'utilisateur quitte la navigation plein écran alors qu'un audio est en cours de lecture THEN le système continue de jouer l'audio sans qu'il soit possible de l'arrêter

3.2 WHEN l'audio continue après la fermeture de la navigation THEN le widget de la liste reste bloqué en état "loading" et ne reflète pas l'état réel (play/pause/position) du lecteur

**Bug 4 — Navigation dans l'Album Hybride**

4.1 WHEN un échantillon contient à la fois des images et des audios (album hybride) THEN le système bloque visuellement le PageView et empêche l'utilisateur de swiper jusqu'au 3ème média ou au-delà

**Bug 5 — Stabilisation Biométrique**

5.1 WHEN l'utilisateur navigue entre les médias en plein écran THEN le système déclenche aléatoirement une demande d'authentification biométrique (empreinte digitale)

5.2 WHEN l'utilisateur ajoute un fichier à un échantillon THEN le système déclenche une demande d'authentification biométrique non sollicitée

---

### Expected Behavior (Correct)

**Bug 1 — "Trou Noir" (Chargement Bloquant)**

2.1 WHEN l'utilisateur lance la lecture d'un audio depuis la liste THEN le système SHALL initialiser le lecteur audio de manière asynchrone sans jamais bloquer le thread UI ni afficher d'écran noir

2.2 WHEN le chargement audio est en cours THEN le système SHALL permettre à l'utilisateur de swiper librement vers le média suivant dans le PageView

**Bug 2 — "Pop Scope" (Fermeture de la Pensée)**

2.3 WHEN l'utilisateur tente de quitter la navigation plein écran THEN le système SHALL exécuter un Navigator.of(context).pop() explicite qui ne dépile que la route plein écran, laissant la Pensée intacte dans la pile de navigation

**Bug 3 — Synchronisation et Instance Unique**

2.4 WHEN l'utilisateur quitte la navigation plein écran alors qu'un audio est en cours THEN le système SHALL maintenir un AudioPlayer unique et partagé dont l'état (play/pause/position) est immédiatement reflété dans le widget de la liste

2.5 WHEN l'utilisateur revient à la liste depuis la navigation plein écran THEN le système SHALL afficher le widget audio dans l'état exact (lecture, pause, position) correspondant à l'AudioPlayer singleton

**Bug 4 — Navigation dans l'Album Hybride**

2.6 WHEN un échantillon contient à la fois des images et des audios THEN le système SHALL pré-charger les métadonnées de tous les médias avant d'ouvrir la navigation, de sorte que le PageView soit fluide et navigable dès l'ouverture

**Bug 5 — Stabilisation Biométrique**

2.7 WHEN l'utilisateur navigue entre les médias en plein écran THEN le système SHALL ne déclencher aucune authentification biométrique

2.8 WHEN l'utilisateur ajoute un fichier à un échantillon THEN le système SHALL ne déclencher aucune authentification biométrique

---

### Unchanged Behavior (Regression Prevention)

3.1 WHEN l'utilisateur déverrouille un dossier sécurisé (Sealed Folder) THEN le système SHALL CONTINUE TO déclencher l'authentification biométrique via le FolderService lors de ce déverrouillage initial uniquement

3.2 WHEN l'utilisateur lit un audio non chiffré depuis la liste THEN le système SHALL CONTINUE TO lire le fichier correctement avec le lecteur inline AudioPlayerWidget

3.3 WHEN l'utilisateur lit un audio chiffré depuis un dossier sécurisé THEN le système SHALL CONTINUE TO déchiffrer et lire le fichier via AudioStreamService sans exposer les données en clair sur le disque

3.4 WHEN l'utilisateur ouvre la galerie d'images d'un échantillon THEN le système SHALL CONTINUE TO afficher les images dans un PageView plein écran avec navigation par swipe

3.5 WHEN un seul audio est en cours de lecture et l'utilisateur en lance un autre THEN le système SHALL CONTINUE TO arrêter le premier audio avant de démarrer le second (instance unique AudioPlaybackService)

3.6 WHEN l'utilisateur fait glisser le slider de progression dans le lecteur plein écran ou dans la liste THEN le système SHALL CONTINUE TO effectuer le seek correctement sur l'AudioPlayer singleton

3.7 WHEN l'utilisateur navigue entre les Pensées THEN le système SHALL CONTINUE TO conserver ou arrêter l'audio selon le comportement actuel sans régression
