# Implementation Tasks — audio-navigation-refonte

## Tasks

- [x] 1. Bug 1 — Supprimer le guard `_isInitialized` dans ProAudioPlayer
  - [x] 1.1 Supprimer le champ `bool _isInitialized` et toutes ses assignations
  - [x] 1.2 Supprimer le bloc `if (!_isInitialized)` qui retourne un PopScope avec CircularProgressIndicator
  - [x] 1.3 Supprimer le bloc `if (_errorMessage != null)` qui retourne un PopScope (garder l'affichage d'erreur inline dans le Scaffold principal)
  - [x] 1.4 Rendre `_initializeAudio()` fire-and-forget : supprimer les `setState(() { _isInitialized = ... })`

- [x] 2. Bug 2 — Supprimer tous les PopScope dans ProAudioPlayer et GalleryViewer
  - [x] 2.1 Dans `pro_audio_player.dart` : remplacer les 3 `PopScope(child: Scaffold(...))` par `Scaffold(...)` direct
  - [x] 2.2 Dans `sample_item.dart` (GalleryViewer) : remplacer les 2 `PopScope(child: Scaffold(...))` par `Scaffold(...)` direct

- [x] 3. Bug 3 — AudioPlayerWidget lit directement depuis AudioPlaybackService
  - [x] 3.1 Supprimer `bool _isInitialized` et le bloc `if (!_isInitialized)` dans `audio_player_widget.dart`
  - [x] 3.2 Remplacer les getters locaux `_isPlaying`, `_duration`, `_position` par des lectures directes depuis `_audioService` dans `build()`
  - [x] 3.3 Simplifier `_initializeAudio()` : ne plus positionner `_isInitialized`, juste synchroniser l'état si le fichier est déjà actif

- [x] 4. Bug 4 — Pré-construire `_allImages` dans `initState` de GalleryViewer
  - [x] 4.1 Déclarer `late List<_GalleryImage> _allImages` comme champ d'instance dans `_GalleryViewerState`
  - [x] 4.2 Construire `_allImages` une seule fois dans `initState`, avant l'initialisation du `PageController`
  - [x] 4.3 Dans `build()`, utiliser `_allImages` au lieu de reconstruire la liste — supprimer `context.watch<BlockService>()` pour la construction de la liste

- [ ] 5. Bug 5 — Wrapper navigation plein écran et FilePicker avec `isInsideSecureZone`
  - [x] 5.1 Dans `_openGallery()` de `SampleItem` : ajouter `BiometricService.isInsideSecureZone = true` avant push, `.then((_) => BiometricService.isInsideSecureZone = false)` après
  - [x] 5.2 Dans `_openAudioFullScreen()` de `SampleItem` : même pattern que 5.1
  - [x] 5.3 Dans `media_add_menu.dart` `_addImages()` et `_addAudio()` : wrapper FilePicker/ImagePicker avec `isInsideSecureZone = true` dans try/finally
