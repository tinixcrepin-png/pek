# audio-navigation-refonte — Bugfix Design

## Overview

Cinq bugs critiques affectent le système audio/navigation de l'application Pék. Ce document formalise les conditions de bug, les comportements attendus, les causes racines hypothétiques et la stratégie de correction pour chacun.

Les bugs couvrent : un écran noir bloquant (`ProAudioPlayer._isInitialized`), une corruption de la pile de navigation (`PopScope`), une désynchronisation de l'état audio (`AudioPlayerWidget` instance indépendante), un blocage du `PageView` dans les albums hybrides (`GalleryViewer._allImages` lazy), et des déclenchements intempestifs de biométrie lors de la navigation interne.

## Glossary

- **Bug_Condition (C)** : La condition d'entrée qui déclenche le comportement défectueux
- **Property (P)** : Le comportement correct attendu lorsque C est vraie
- **Preservation** : Les comportements existants qui ne doivent pas être altérés par le correctif
- **AudioPlaybackService** : Singleton `ChangeNotifier` dans `lib/services/audio_playback_service.dart` — source unique de vérité pour l'état audio
- **ProAudioPlayer** : Lecteur plein écran dans `lib/widgets/pro_audio_player.dart`, ouvert via `PageRouteBuilder`
- **AudioPlayerWidget** : Widget inline dans `lib/widgets/audio_player_widget.dart`, affiché dans la liste
- **GalleryViewer** : Visionneuse plein écran dans `lib/widgets/sample_item.dart`, ouverte via `PageRouteBuilder`
- **_isInitialized** : Flag booléen dans `ProAudioPlayer` et `AudioPlayerWidget` qui bloque le rendu UI tant que l'audio n'est pas chargé
- **PopScope** : Widget Flutter qui intercepte le geste de retour — utilisé incorrectement dans `ProAudioPlayer` et `GalleryViewer`
- **isInsideSecureZone** : Flag statique `BiometricService.isInsideSecureZone` positionné dans `BlockPage` pour désactiver le verrou biométrique de l'app

## Bug Details

### Bug 1 — "Trou Noir" : Chargement Bloquant

Le bug se manifeste quand `ProAudioPlayer` est ouvert : `_isInitialized` est `false` au départ, ce qui force le `build()` à retourner un `Scaffold` avec un `CircularProgressIndicator`. L'audio démarre en arrière-plan via `_audioService.playAudio(...)` (appel `await` dans `initState`), mais le flag `_isInitialized` n'est mis à `true` qu'après la résolution de ce `Future`. Pendant ce temps, l'UI est bloquée sur un écran noir — le `PageView` parent ne peut pas être swipé.

**Formal Specification :**
```
FUNCTION isBugCondition_1(widget)
  INPUT: widget de type ProAudioPlayer
  OUTPUT: boolean

  RETURN widget._isInitialized == false
         AND widget est en cours de rendu (build() appelé)
         AND _audioService.playAudio() n'a pas encore résolu
END FUNCTION
```

**Exemples :**
- L'utilisateur tape sur un `AudioPlayerWidget` → `_openAudioFullScreen` est appelé → `ProAudioPlayer` s'ouvre → écran noir pendant 1-3 secondes, l'audio est audible mais l'UI est bloquée
- L'utilisateur essaie de swiper vers le média suivant dans le `PageView` pendant le chargement → impossible, le `PageView` est bloqué par le `Scaffold` opaque

---

### Bug 2 — "Pop Scope" : Fermeture de la Pensée

`ProAudioPlayer` et `GalleryViewer` utilisent `PopScope(canPop: false, onPopInvoked: ...)`. Quand `canPop: false`, Flutter intercepte le geste de retour et appelle `onPopInvoked(false)`. Le handler appelle `Navigator.pop(context)`. Mais dans certains contextes (notamment quand la route plein écran est empilée sur une `BlockPage` elle-même dans une `MaterialPageRoute`), le `pop()` dépile la mauvaise route ou déclenche un double-pop, fermant la `BlockPage` entière.

**Formal Specification :**
```
FUNCTION isBugCondition_2(navigationEvent)
  INPUT: navigationEvent de type BackGestureOrButtonPress
  OUTPUT: boolean

  RETURN navigationEvent.source IN [ProAudioPlayer, GalleryViewer]
         AND PopScope.canPop == false
         AND Navigator.pop() dépile plus d'une route
END FUNCTION
```

**Exemples :**
- L'utilisateur ouvre un audio plein écran depuis une `BlockPage` → appuie sur le bouton retour → la `BlockPage` entière se ferme au lieu de revenir à la liste des échantillons
- L'utilisateur ouvre la galerie → swipe down ou appuie retour → retour à l'écran d'accueil au lieu de la `BlockPage`

---

### Bug 3 — "Instance Unique" : Désynchronisation Audio

`AudioPlayerWidget` appelle `_initializeAudio()` dans `initState` et maintient ses propres flags `_isPlaying`, `_duration`, `_position`. Bien qu'il écoute `AudioPlaybackService` via `addListener`, la synchronisation initiale est incomplète : si `_audioService.currentFilePath != widget.filePath`, le widget se met en état `_isInitialized = true` sans synchroniser la durée. Quand l'utilisateur revient de `ProAudioPlayer` (qui a joué le fichier), le widget inline reste en état "loading" ou affiche une durée à zéro.

**Formal Specification :**
```
FUNCTION isBugCondition_3(widget)
  INPUT: widget de type AudioPlayerWidget
  OUTPUT: boolean

  RETURN _audioService.currentFilePath == widget.filePath
         AND (_isPlaying != _audioService.isPlaying
              OR _duration != _audioService.duration
              OR _position != _audioService.position)
END FUNCTION
```

**Exemples :**
- L'utilisateur joue un audio depuis `ProAudioPlayer`, ferme le lecteur → le `AudioPlayerWidget` dans la liste affiche le bouton "play" alors que l'audio est en cours
- L'utilisateur revient à la liste → le slider de progression est à zéro alors que l'audio est à mi-chemin

---

### Bug 4 — "Album Hybride" : PageView Bloqué

Dans `GalleryViewer.build()`, la liste `allImages` est reconstruite à chaque appel de `build()` via `context.watch<BlockService>()`. Le `PageController` est initialisé dans `initState` avec `_currentIndex` calculé sur une liste temporaire. Si la liste reconstruite en `build()` a une longueur différente de celle utilisée dans `initState` (par exemple si des blocs sont chargés de manière asynchrone), le `PageController.initialPage` est invalide, ce qui bloque le `PageView`.

**Formal Specification :**
```
FUNCTION isBugCondition_4(gallery)
  INPUT: gallery de type GalleryViewer avec samples contenant images ET audios
  OUTPUT: boolean

  RETURN allImages calculé dans build() != allImages calculé dans initState()
         AND PageController.initialPage >= allImages.length dans build()
END FUNCTION
```

**Exemples :**
- Un échantillon contient 2 images + 1 audio → `initState` calcule 3 items, `_currentIndex = 0` → `build()` recalcule 3 items mais dans un ordre différent → swipe vers le 3ème item bloque
- L'utilisateur essaie de swiper au-delà du 2ème média → le `PageView` se fige

---

### Bug 5 — "Biométrie" : Déclenchements Intempestifs

`BiometricService.isInsideSecureZone` est positionné à `true` dans `BlockPage.initState()` et remis à `false` dans `BlockPage.dispose()`. Quand l'utilisateur navigue vers `GalleryViewer` ou `ProAudioPlayer` (via `PageRouteBuilder` empilé sur `BlockPage`), `BlockPage` n'est pas disposé mais peut être partiellement inactif. Si l'app passe en arrière-plan pendant la navigation plein écran (ex: l'utilisateur ouvre le sélecteur de fichiers ou le système affiche une notification), `isInsideSecureZone` peut être `false` à ce moment, déclenchant le verrou biométrique de l'app au retour.

**Formal Specification :**
```
FUNCTION isBugCondition_5(navigationContext)
  INPUT: navigationContext décrivant la route active
  OUTPUT: boolean

  RETURN navigationContext.activeRoute IN [GalleryViewer, ProAudioPlayer, FilePicker]
         AND BiometricService.isInsideSecureZone == false
         AND app revient au premier plan après > 10 secondes
END FUNCTION
```

**Exemples :**
- L'utilisateur ouvre la galerie → l'app passe en arrière-plan (notification) → revient → demande biométrique intempestive
- L'utilisateur ajoute un fichier audio (FilePicker) → le sélecteur de fichiers met l'app en arrière-plan → retour → demande biométrique

## Expected Behavior

### Preservation Requirements

**Comportements inchangés :**
- Le déverrouillage d'un dossier sécurisé (Sealed Folder) via `SecureFolderUnlockScreen` doit continuer à déclencher la biométrie normalement
- La lecture d'un audio non chiffré depuis la liste doit continuer à fonctionner avec `AudioPlayerWidget`
- La lecture d'un audio chiffré depuis un dossier sécurisé doit continuer à déchiffrer via `AudioStreamService`
- L'ouverture de la galerie d'images doit continuer à afficher les images dans un `PageView` plein écran
- Un seul audio peut jouer à la fois — démarrer un second audio arrête le premier (singleton `AudioPlaybackService`)
- Le seek via slider dans le lecteur plein écran et dans la liste doit continuer à fonctionner
- La navigation entre les Pensées ne doit pas régresser

**Scope :**
Tous les inputs qui ne correspondent pas aux conditions de bug (C1 à C5) doivent être complètement non affectés par les correctifs. Cela inclut :
- Les clics souris/tap sur les boutons audio
- La navigation par swipe dans la galerie d'images (sans album hybride)
- Le déverrouillage biométrique des dossiers sécurisés
- L'ajout de fichiers dans des dossiers non sécurisés

## Hypothesized Root Cause

### Bug 1 — "Trou Noir"

1. **Guard `_isInitialized` bloquant** : `ProAudioPlayer.build()` retourne un `Scaffold` opaque avec `CircularProgressIndicator` tant que `_isInitialized == false`. Ce flag n'est mis à `true` qu'après la résolution de `_audioService.playAudio()` dans `_initializeAudio()`. Le chargement audio (déchiffrement + buffering réseau) peut prendre 1-5 secondes.
2. **`await` dans `initState`** : `_initializeAudio()` est appelé sans `await` dans `initState`, mais la fonction elle-même est `async` et fait un `await _audioService.playAudio(...)`. Le `setState(() { _isInitialized = true; })` n'est appelé qu'après ce `await`, bloquant l'UI.
3. **Pas de rendu intermédiaire** : Il n'existe pas de rendu "player prêt mais audio en chargement" — soit le player est caché (loading), soit il est visible (initialisé).

### Bug 2 — "Pop Scope"

1. **`canPop: false` + `Navigator.pop()` manuel** : `PopScope(canPop: false)` empêche Flutter de gérer le pop automatiquement. Le handler `onPopInvoked(false)` appelle `Navigator.pop(context)`. Dans une pile `HomePage → BlockPage → ProAudioPlayer`, ce `pop()` peut dépiler `BlockPage` si le contexte résolu n'est pas celui de la route `ProAudioPlayer`.
2. **Contexte ambigu** : Le `context` passé à `Navigator.pop(context)` dans `onPopInvoked` peut référencer un ancêtre dans la pile plutôt que la route courante.
3. **Redondance avec `onClose`** : `ProAudioPlayer` reçoit un callback `onClose` qui appelle déjà `Navigator.pop(context)` depuis `SampleItem`. Le `PopScope` crée un double mécanisme conflictuel.

### Bug 3 — "Instance Unique"

1. **Synchronisation initiale incomplète** : Dans `_initializeAudio()`, si `_audioService.currentFilePath != widget.filePath`, le widget se contente de `setState(() { _isInitialized = true; })` sans synchroniser `_duration`, `_position`, `_isPlaying` depuis le service.
2. **Listener ajouté après init** : `_audioService.addListener(_onAudioServiceUpdated)` est appelé dans `initState`, mais si le service notifie pendant `_initializeAudio()` (avant que le listener soit actif), la mise à jour est manquée.
3. **État local redondant** : `AudioPlayerWidget` maintient `_isPlaying`, `_duration`, `_position` en local alors que ces valeurs sont déjà dans `AudioPlaybackService`. La désynchronisation est structurelle.

### Bug 4 — "Album Hybride"

1. **Liste reconstruite à chaque `build()`** : `GalleryViewer.build()` utilise `context.watch<BlockService>()` et reconstruit `allImages` à chaque notification. Le `PageController` est initialisé dans `initState` avec un index calculé sur une liste temporaire qui peut différer de celle du premier `build()`.
2. **Ordre non déterministe** : La liste temporaire dans `initState` et la liste dans `build()` utilisent la même logique mais peuvent produire des résultats différents si `BlockService` notifie entre les deux.
3. **`PageController.initialPage` invalide** : Si `_currentIndex` calculé dans `initState` dépasse la longueur de `allImages` dans `build()`, le `PageView` lève une exception ou se bloque.

### Bug 5 — "Biométrie"

1. **`isInsideSecureZone` non propagé aux routes plein écran** : `BiometricService.isInsideSecureZone = true` est positionné dans `BlockPage.initState()` mais pas dans `GalleryViewer` ni `ProAudioPlayer`. Quand ces routes sont actives, `BlockPage` est toujours dans la pile (non disposé) donc `isInsideSecureZone` reste `true` — mais si `BlockPage` est disposé avant (ex: navigation directe), le flag est `false`.
2. **FilePicker met l'app en arrière-plan** : `FilePicker.platform.pickFiles()` et `ImagePicker.pickMultiImage()` suspendent l'app Flutter (l'OS prend le focus). `didChangeAppLifecycleState(paused)` est appelé. Si `isInternalAuthProcess` n'est pas `true` à ce moment, `_pausedAt` est enregistré. Au retour, si > 10 secondes, le verrou biométrique se déclenche.
3. **`isInternalAuthProcess` non positionné pour FilePicker** : `BiometricService.runInternal()` n'est appelé que pour les vrais appels `local_auth`. Le FilePicker n'est pas wrappé, donc le lifecycle observer ne sait pas que l'app est en arrière-plan pour une raison légitime.

## Correctness Properties

Property 1: Bug Condition — Trou Noir (Chargement Non Bloquant)

_For any_ ouverture de `ProAudioPlayer` (isBugCondition_1 returns true), le widget corrigé SHALL afficher immédiatement l'UI du lecteur (album art, slider, boutons) sans écran noir, et SHALL lancer le chargement audio en arrière-plan de manière asynchrone sans bloquer le thread UI ni le `PageView` parent.

**Validates: Requirements 2.1, 2.2**

Property 2: Bug Condition — Pop Scope (Navigation Correcte)

_For any_ geste de retour depuis `ProAudioPlayer` ou `GalleryViewer` (isBugCondition_2 returns true), le code corrigé SHALL dépiler exactement une route (la route plein écran), laissant la `BlockPage` et la pile de navigation parente intactes.

**Validates: Requirements 2.3**

Property 3: Bug Condition — Instance Unique (Synchronisation Audio)

_For any_ état où `_audioService.currentFilePath == widget.filePath` (isBugCondition_3 returns true), le `AudioPlayerWidget` corrigé SHALL afficher exactement `_audioService.isPlaying`, `_audioService.duration`, et `_audioService.position` sans délai ni état intermédiaire incorrect.

**Validates: Requirements 2.4, 2.5**

Property 4: Bug Condition — Album Hybride (PageView Fluide)

_For any_ `GalleryViewer` ouvert avec un échantillon contenant images ET audios (isBugCondition_4 returns true), le code corrigé SHALL permettre de swiper librement vers tous les médias (y compris le 3ème et au-delà) dès l'ouverture, sans blocage du `PageView`.

**Validates: Requirements 2.6**

Property 5: Bug Condition — Biométrie (Aucun Déclenchement Intempestif)

_For any_ navigation vers `GalleryViewer`, `ProAudioPlayer`, ou `FilePicker` (isBugCondition_5 returns true), le code corrigé SHALL ne déclencher aucune demande d'authentification biométrique liée au verrou applicatif, même si l'app passe en arrière-plan pendant > 10 secondes.

**Validates: Requirements 2.7, 2.8**

Property 6: Preservation — Comportements Inchangés

_For any_ input où aucune des conditions de bug (C1 à C5) ne s'applique (isBugCondition returns false pour tous), le code corrigé SHALL produire exactement le même résultat que le code original, préservant la lecture audio, la galerie d'images, le déverrouillage des dossiers sécurisés, et le verrou biométrique applicatif.

**Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7**

## Fix Implementation

### Bug 1 — "Trou Noir" : Supprimer le guard `_isInitialized`

**Fichier** : `lib/widgets/pro_audio_player.dart`

**Fonction** : `_ProAudioPlayerState.build()`

**Changements spécifiques :**
1. **Supprimer le bloc `if (!_isInitialized)`** : Retirer entièrement le `return PopScope(... CircularProgressIndicator ...)` conditionnel. Le player UI doit toujours être rendu.
2. **Supprimer le flag `_isInitialized`** : Le champ `bool _isInitialized` et tous ses usages dans `_ProAudioPlayerState` sont supprimés.
3. **Rendre `_initializeAudio()` fire-and-forget** : L'appel dans `initState` reste sans `await`. La fonction lance `_audioService.playAudio()` en arrière-plan. Le listener `_onAudioServiceUpdated` met à jour l'UI quand l'audio est prêt.
4. **Afficher un état "chargement" inline** : Dans le `build()`, si `_duration == Duration.zero && !_isPlaying`, le slider et les boutons peuvent afficher un état désactivé/grisé — mais le `Scaffold` complet est toujours rendu.

---

### Bug 2 — "Pop Scope" : Remplacer PopScope par pop direct

**Fichiers** : `lib/widgets/pro_audio_player.dart`, `lib/widgets/sample_item.dart` (GalleryViewer)

**Changements spécifiques :**
1. **Supprimer tous les `PopScope`** dans `ProAudioPlayer` (3 occurrences : error state, loading state, main state) et dans `GalleryViewer` (2 occurrences : empty state, main state).
2. **Remplacer par `Scaffold` direct** : Chaque `PopScope(child: Scaffold(...))` devient simplement `Scaffold(...)`.
3. **Le bouton close et le geste de retour** utilisent déjà `Navigator.of(context).pop()` — ce comportement est conservé. Flutter gère le pop automatiquement pour les routes `PageRouteBuilder` sans `PopScope`.
4. **Supprimer le callback `onClose`** de `ProAudioPlayer` ou le simplifier : `onClose` appelait `Navigator.pop(context)` depuis `SampleItem`, ce qui est redondant avec le comportement natif. Le callback peut être conservé pour d'autres usages mais ne doit pas appeler `pop()` en double.

---

### Bug 3 — "Instance Unique" : AudioPlayerWidget écoute le singleton

**Fichier** : `lib/widgets/audio_player_widget.dart`

**Changements spécifiques :**
1. **Supprimer les flags locaux redondants** : `_isInitialized`, `_isPlaying`, `_duration`, `_position` sont remplacés par des getters qui lisent directement depuis `_audioService` quand `_audioService.currentFilePath == widget.filePath`.
2. **`_initializeAudio()` simplifié** : La fonction ne fait plus que vérifier si le service joue déjà ce fichier. Elle ne positionne plus de flag `_isInitialized`.
3. **`build()` lit depuis le service** : `_isPlaying` → `_audioService.currentFilePath == widget.filePath && _audioService.isPlaying`. `_duration` → `_audioService.currentFilePath == widget.filePath ? _audioService.duration : Duration.zero`. Idem pour `_position`.
4. **Supprimer le bloc `if (!_isInitialized)`** dans `build()` : Le widget inline ne doit jamais afficher un spinner bloquant — il affiche directement le player avec l'état courant du service.

---

### Bug 4 — "Album Hybride" : Pré-construire la liste dans `initState`

**Fichier** : `lib/widgets/sample_item.dart` (classe `_GalleryViewerState`)

**Changements spécifiques :**
1. **Déplacer la construction de `_allImages` dans `initState`** : La liste `List<_GalleryImage> _allImages` est construite une seule fois dans `initState`, avant l'initialisation du `PageController`.
2. **Supprimer la reconstruction dans `build()`** : `build()` utilise `_allImages` (champ d'instance) au lieu de reconstruire la liste à chaque appel. `context.watch<BlockService>()` peut être conservé pour d'autres réactivités mais ne doit pas reconstruire `_allImages`.
3. **`PageController` initialisé après `_allImages`** : `_pageController = PageController(initialPage: _currentIndex)` est appelé après que `_allImages` est complet, garantissant que `_currentIndex` est valide.

---

### Bug 5 — "Biométrie" : Étendre `isInsideSecureZone` aux routes plein écran

**Fichiers** : `lib/widgets/sample_item.dart` (`_openGallery`, `_openAudioFullScreen`), `lib/widgets/media_add_menu.dart`

**Changements spécifiques :**
1. **Positionner `isInsideSecureZone = true` avant la navigation plein écran** : Dans `_openGallery()` et `_openAudioFullScreen()` de `SampleItem`, ajouter `BiometricService.isInsideSecureZone = true` avant `Navigator.of(context).push(...)`.
2. **Remettre `isInsideSecureZone = false` au retour** : Utiliser `.then((_) => BiometricService.isInsideSecureZone = false)` sur le `Future` retourné par `Navigator.push()`, ou utiliser un `try/finally` dans la fonction.
3. **Wrapper FilePicker avec `isInsideSecureZone`** : Dans `MediaAddMenu._addImages()` et `_addAudio()`, positionner `BiometricService.isInsideSecureZone = true` avant l'appel au picker et `false` après (dans un `try/finally`).
4. **Alternative pour FilePicker** : Utiliser `BiometricService.isInternalAuthProcess = true` pendant l'appel FilePicker pour que le lifecycle observer ignore le `paused` event. Remettre à `false` dans `finally`.

## Testing Strategy

### Validation Approach

La stratégie suit deux phases : d'abord exécuter les tests exploratoires sur le code NON corrigé pour confirmer les causes racines, puis vérifier que les correctifs fonctionnent et ne régressent pas.

### Exploratory Bug Condition Checking

**Objectif** : Confirmer les causes racines avant d'implémenter les correctifs.

**Test Plan** : Écrire des tests unitaires qui simulent les conditions de bug sur le code actuel et observer les échecs.

**Test Cases :**
1. **Trou Noir** : Créer un `ProAudioPlayer` en test, vérifier que `build()` retourne un `CircularProgressIndicator` avant que `_initializeAudio()` se résolve (échouera sur code non corrigé car c'est le comportement actuel)
2. **Pop Scope** : Simuler un `BackButtonDispatcher` sur une pile `BlockPage → ProAudioPlayer`, vérifier que la pile contient encore `BlockPage` après le pop (échouera car `PopScope` peut dépiler la mauvaise route)
3. **Instance Unique** : Créer un `AudioPlayerWidget` avec `filePath = "test.mp3"`, simuler `_audioService.currentFilePath = "test.mp3"` et `_audioService.isPlaying = true`, vérifier que `_isPlaying` du widget est `true` immédiatement (échouera si la synchronisation initiale est manquée)
4. **Album Hybride** : Créer un `GalleryViewer` avec 2 images + 1 audio, vérifier que `_pageController.initialPage` est valide pour tous les indices (peut échouer si la liste est reconstruite différemment)
5. **Biométrie** : Vérifier que `BiometricService.isInsideSecureZone` est `true` pendant l'exécution de `_openGallery()` (échouera car le flag n'est pas positionné)

**Expected Counterexamples :**
- `ProAudioPlayer.build()` retourne un spinner au lieu du player UI
- `Navigator` stack contient moins de routes qu'attendu après un pop depuis `ProAudioPlayer`
- `AudioPlayerWidget._isPlaying` est `false` alors que `_audioService.isPlaying` est `true`
- `PageController.initialPage` invalide pour un album hybride
- `BiometricService.isInsideSecureZone == false` pendant la navigation plein écran

### Fix Checking

**Objectif** : Vérifier que pour tous les inputs où la condition de bug est vraie, le code corrigé produit le comportement attendu.

**Pseudocode :**
```
FOR ALL widget WHERE isBugCondition_1(widget) DO
  result := ProAudioPlayer_fixed.build()
  ASSERT result is NOT CircularProgressIndicator
  ASSERT result contains Scaffold with player UI
END FOR

FOR ALL event WHERE isBugCondition_2(event) DO
  stackBefore := Navigator.pages.length
  triggerBackGesture()
  ASSERT Navigator.pages.length == stackBefore - 1
  ASSERT Navigator.pages.last is BlockPage
END FOR

FOR ALL widget WHERE isBugCondition_3(widget) DO
  ASSERT widget._isPlaying == _audioService.isPlaying
  ASSERT widget._duration == _audioService.duration
  ASSERT widget._position == _audioService.position
END FOR

FOR ALL gallery WHERE isBugCondition_4(gallery) DO
  ASSERT gallery._pageController.initialPage < gallery._allImages.length
  ASSERT gallery can swipe to last item
END FOR

FOR ALL nav WHERE isBugCondition_5(nav) DO
  ASSERT BiometricService.isInsideSecureZone == true DURING navigation
  ASSERT no biometric prompt triggered on app resume
END FOR
```

### Preservation Checking

**Objectif** : Vérifier que pour tous les inputs où aucune condition de bug ne s'applique, le code corrigé produit le même résultat que le code original.

**Pseudocode :**
```
FOR ALL input WHERE NOT isBugCondition(input) DO
  ASSERT original_behavior(input) == fixed_behavior(input)
END FOR
```

**Test Plan** : Observer le comportement sur le code NON corrigé pour les cas de preservation, puis écrire des tests property-based qui vérifient que ces comportements sont maintenus après correction.

**Test Cases :**
1. **Preservation Audio Non Chiffré** : Vérifier que `AudioPlayerWidget` joue correctement un fichier `.mp3` non chiffré après le correctif Bug 3
2. **Preservation Galerie Images** : Vérifier que `GalleryViewer` avec uniquement des images (pas d'audio) fonctionne identiquement après le correctif Bug 4
3. **Preservation Déverrouillage Dossier** : Vérifier que `SecureFolderUnlockScreen` déclenche toujours la biométrie normalement après le correctif Bug 5
4. **Preservation Singleton Audio** : Vérifier qu'un second audio arrête le premier après les correctifs Bugs 1 et 3
5. **Preservation Seek** : Vérifier que le slider de progression effectue le seek correctement après le correctif Bug 3

### Unit Tests

- Tester `ProAudioPlayer.build()` retourne le player UI immédiatement (sans `_isInitialized` guard)
- Tester que `Navigator.pop()` depuis `ProAudioPlayer` ne dépile qu'une route
- Tester que `AudioPlayerWidget` reflète l'état de `AudioPlaybackService` sans délai
- Tester que `GalleryViewer._allImages` est identique entre `initState` et `build()`
- Tester que `BiometricService.isInsideSecureZone` est `true` pendant `_openGallery()` et `_openAudioFullScreen()`

### Property-Based Tests

- Générer des états aléatoires de `AudioPlaybackService` (filePath, isPlaying, position, duration) et vérifier que `AudioPlayerWidget` les reflète fidèlement (Property 3)
- Générer des listes aléatoires de samples (images + audios) et vérifier que `GalleryViewer` peut naviguer vers tous les items (Property 4)
- Générer des séquences aléatoires de navigation (open gallery, open audio, back) et vérifier que la pile de navigation est toujours cohérente (Property 2)
- Générer des scénarios aléatoires d'app lifecycle (paused/resumed) pendant la navigation plein écran et vérifier qu'aucune biométrie intempestive n'est déclenchée (Property 5)

### Integration Tests

- Test complet : ouvrir un audio depuis la liste → vérifier que le player UI s'affiche immédiatement → fermer → vérifier que la `BlockPage` est toujours visible
- Test complet : ouvrir un album hybride → swiper jusqu'au dernier média → fermer → vérifier la pile de navigation
- Test complet : ouvrir la galerie → mettre l'app en arrière-plan 15 secondes → revenir → vérifier qu'aucune biométrie n'est demandée
- Test complet : jouer un audio depuis la liste → ouvrir le lecteur plein écran → fermer → vérifier que le widget inline reflète l'état correct (play/pause/position)
