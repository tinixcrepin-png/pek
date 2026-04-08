# Requirements Document

## Introduction

Ce document décrit les exigences pour le dictaphone sécurisé intégré au système multimédia de l'application Flutter de prise de notes. La fonctionnalité permet à l'utilisateur d'enregistrer des mémos vocaux directement depuis la page d'un bloc (`BlockPage`), sans quitter la vue courante. Si le bloc appartient à un dossier scellé (chiffré), l'enregistrement est automatiquement chiffré avec AES-256-CBC avant d'être persisté, garantissant l'atomicité : aucune entrée fantôme n'est créée en cas d'échec du chiffrement.

## Glossaire

- **Dictaphone** : Composant d'enregistrement audio intégré à l'interface, accessible sans navigation vers une nouvelle page.
- **RecorderToolbar** : Barre fine affichée au-dessus du champ de saisie, contenant le timer, la visualisation d'amplitude et les contrôles d'enregistrement.
- **AudioRecordingService** : Service Dart gérant le cycle de vie de l'enregistrement (permissions, démarrage, pause, reprise, arrêt, annulation) via le package `record`.
- **EncryptionService** : Service Dart existant qui chiffre un fichier avec AES-256-CBC + PKCS7 via `compute()` (hors thread principal).
- **BlockService** : Service Dart existant gérant la persistance des blocs et des échantillons dans Hive.
- **MasterKey** : Clé AES-256 (32 octets) stockée en RAM dans `_unlockedFolderKeys` pour les dossiers déverrouillés.
- **Sample** : Bloc multimédia (audio ou image) attaché à un bloc parent, créé via `BlockService.createSample()`.
- **Dossier scellé** : Dossier `IdeaFolder` dont `isSecure == true` et dont la `MasterKey` est présente en RAM.
- **Fichier temporaire** : Fichier `.m4a` brut créé dans le répertoire temporaire système pendant l'enregistrement.
- **Fichier chiffré** : Fichier `.m4a.enc` produit par `EncryptionService.encryptFileWithKey()`, stocké dans le répertoire `media/` de l'application.
- **AudioPlayerWidget** : Widget existant affichant un lecteur audio pour un `Sample`.

---

## Requirements

### Requirement 1 : Point d'entrée — Menu contextuel du bouton microphone

**User Story:** En tant qu'utilisateur, je veux taper sur le bouton microphone et voir deux options (importer ou enregistrer), afin de choisir le flux approprié sans quitter la page.

#### Acceptance Criteria

1. WHEN l'utilisateur appuie sur le bouton microphone dans `BlockPage`, THE Interface SHALL afficher un menu contextuel proposant exactement deux actions : « Importer » et « Enregistrer ».
2. WHEN l'utilisateur sélectionne « Importer », THE Interface SHALL déclencher le flux `_pickAndAddAudio()` existant via `FilePicker` et fermer le menu.
3. WHEN l'utilisateur sélectionne « Enregistrer », THE Interface SHALL fermer le menu et activer le mode enregistrement (`_isRecordingMode = true`) sans naviguer vers une nouvelle page.
4. WHEN le menu contextuel est visible, THE Interface SHALL le fermer si l'utilisateur appuie en dehors de celui-ci.

---

### Requirement 2 : Interface de la RecorderToolbar

**User Story:** En tant qu'utilisateur, je veux voir une barre d'enregistrement compacte juste au-dessus du champ de saisie, afin de contrôler l'enregistrement sans perdre le contexte visuel de la page.

#### Acceptance Criteria

1. WHEN `_isRecordingMode` est `true`, THE RecorderToolbar SHALL s'afficher comme un widget inline au-dessus du champ de saisie, sans ouvrir de nouvelle page ni de dialogue modal.
2. THE RecorderToolbar SHALL afficher un timer au format `MM:SS` sur la gauche, mis à jour chaque seconde pendant l'enregistrement actif.
3. THE RecorderToolbar SHALL afficher une visualisation d'amplitude en temps réel au centre, composée de barres animées dont la hauteur reflète l'amplitude du microphone.
4. THE RecorderToolbar SHALL utiliser la couleur d'accent (`accentColor`) du bloc parent pour coloriser les barres de la visualisation d'amplitude.
5. THE RecorderToolbar SHALL afficher un bouton « Stop » (carré rouge) sur la droite pour valider et sauvegarder l'enregistrement.
6. THE RecorderToolbar SHALL afficher un bouton « Pause » (deux barres verticales) permettant de suspendre temporairement l'enregistrement.
7. WHEN l'enregistrement est en pause, THE RecorderToolbar SHALL afficher un bouton « Reprendre » (icône play) à la place du bouton « Pause » et figer la visualisation d'amplitude.
8. THE RecorderToolbar SHALL afficher un bouton d'annulation (icône ×) permettant d'abandonner l'enregistrement sans sauvegarder.

---

### Requirement 3 : Service d'enregistrement audio (`AudioRecordingService`)

**User Story:** En tant que développeur, je veux un service dédié gérant le cycle de vie de l'enregistrement, afin d'isoler la logique d'accès au microphone du code UI.

#### Acceptance Criteria

1. WHEN `startRecording()` est appelé, THE AudioRecordingService SHALL demander la permission microphone de façon asynchrone avant de démarrer l'enregistrement.
2. IF la permission microphone est refusée, THEN THE AudioRecordingService SHALL lever une exception descriptive sans démarrer l'enregistrement.
3. WHEN `startRecording()` est appelé avec la permission accordée, THE AudioRecordingService SHALL créer un fichier temporaire `.m4a` dans le répertoire temporaire système et démarrer l'enregistrement avec l'encodeur `AudioEncoder.aacLc`.
4. THE AudioRecordingService SHALL exposer un `Stream<Amplitude>` mis à jour toutes les 50 ms pour alimenter la visualisation en temps réel.
5. WHEN `pause()` est appelé, THE AudioRecordingService SHALL suspendre l'enregistrement sans fermer le fichier temporaire.
6. WHEN `resume()` est appelé pendant une pause, THE AudioRecordingService SHALL reprendre l'enregistrement dans le même fichier temporaire.
7. WHEN `stopRecording()` est appelé, THE AudioRecordingService SHALL finaliser le fichier `.m4a` et retourner son chemin absolu.
8. WHEN `cancelRecording()` est appelé, THE AudioRecordingService SHALL arrêter l'enregistrement et supprimer le fichier temporaire du disque.

---

### Requirement 4 : Logique de sauvegarde et chiffrement atomique

**User Story:** En tant qu'utilisateur, je veux que mon enregistrement soit automatiquement chiffré si le bloc appartient à un dossier sécurisé, afin que mes données vocales soient protégées de la même façon que le reste du contenu.

#### Acceptance Criteria

1. WHEN l'utilisateur appuie sur « Stop », THE RecorderToolbar SHALL appeler `stopRecording()` pour finaliser le fichier temporaire, puis déclencher le flux de sauvegarde.
2. WHEN le bloc parent appartient à un dossier scellé avec une `MasterKey` présente en RAM, THE BlockService SHALL appeler `EncryptionService.encryptFileWithKey(tempFilePath, masterKey)` avant de persister le chemin dans Hive.
3. WHEN le bloc parent n'appartient pas à un dossier scellé, THE BlockService SHALL copier le fichier temporaire dans le répertoire `media/` de l'application sans chiffrement.
4. IF `EncryptionService.encryptFileWithKey()` lève une exception, THEN THE BlockService SHALL ne pas créer d'entrée dans Hive et SHALL propager l'erreur à l'appelant (règle d'atomicité).
5. WHEN le chiffrement réussit, THE BlockService SHALL supprimer le fichier temporaire brut après avoir créé l'entrée Hive.
6. WHEN la sauvegarde est complète (chiffrée ou non), THE BlockService SHALL appeler `createSample()` avec le chemin final et `mediaType: 'audio'` pour créer le `Sample` dans Hive.
7. THE EncryptionService.encryptFileWithKey() SHALL s'exécuter dans un isolat séparé via `compute()` afin de ne jamais bloquer le thread principal.

---

### Requirement 5 : Affichage post-enregistrement

**User Story:** En tant qu'utilisateur, je veux voir l'enregistrement apparaître immédiatement dans la liste du bloc après validation, afin d'avoir une confirmation visuelle instantanée.

#### Acceptance Criteria

1. WHEN la sauvegarde du `Sample` est complète, THE BlockPage SHALL recharger les données du bloc (`_loadData()`) et afficher le nouvel enregistrement comme un `AudioPlayerWidget` standard dans la liste.
2. THE Interface SHALL ne pas afficher de dialogue de confirmation après la sauvegarde.
3. WHEN la sauvegarde est complète, THE RecorderToolbar SHALL disparaître et `_isRecordingMode` SHALL repasser à `false`.

---

### Requirement 6 : Gestion des erreurs et cas limites

**User Story:** En tant qu'utilisateur, je veux être informé si l'enregistrement ou la sauvegarde échoue, afin de pouvoir réessayer sans perte de données silencieuse.

#### Acceptance Criteria

1. IF le démarrage de l'enregistrement échoue (permission refusée ou erreur matérielle), THEN THE Interface SHALL fermer la `RecorderToolbar` et afficher un message d'erreur via `SnackBar`.
2. IF la sauvegarde ou le chiffrement échoue, THEN THE Interface SHALL afficher un `SnackBar` d'erreur descriptif et SHALL conserver `_isRecordingMode = false` sans créer d'entrée fantôme dans Hive.
3. WHILE un enregistrement est en cours, THE Interface SHALL désactiver le bouton de soumission du champ de saisie pour éviter les conflits d'état.
4. IF le dossier parent est scellé mais que la `MasterKey` est absente de la RAM (dossier verrouillé), THEN THE BlockService SHALL lever une `FolderLockedException` et THE Interface SHALL afficher un message demandant à l'utilisateur de déverrouiller le dossier.
