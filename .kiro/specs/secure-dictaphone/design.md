# Design Document — Secure Dictaphone

## Overview

Le dictaphone sécurisé ajoute un flux d'enregistrement audio inline à `BlockPage`, sans navigation vers une nouvelle page. L'enregistrement est géré par `AudioRecordingService` (package `record`), affiché via `RecorderToolbar` (widget `StatefulWidget` inline), et sauvegardé de façon atomique via `BlockService.createSample()`. Si le bloc appartient à un dossier scellé, le fichier `.m4a` brut est chiffré avec AES-256-CBC via `EncryptionService.encryptFileWithKey()` avant toute écriture dans Hive — garantissant qu'aucune entrée fantôme n'est créée en cas d'échec.

Les deux fichiers principaux (`lib/services/audio_recording_service.dart` et `lib/widgets/audio_recorder_toolbar.dart`) existent déjà dans le dépôt avec une implémentation partielle. Ce document spécifie leur forme finale et les intégrations manquantes.

---

## Architecture

```mermaid
graph TD
    subgraph UI Layer
        BP[BlockPage._buildQuickInput]
        RT[AudioRecorderToolbar]
        QI[GlobalBottomInputField]
    end

    subgraph Service Layer
        ARS[AudioRecordingService]
        BS[BlockService.createSample]
        ES[EncryptionService.encryptFileWithKey]
    end

    subgraph Storage
        HIVE[(Hive Box)]
        MEDIA[media/ directory]
        TEMP[System Temp Dir]
    end

    BP -->|_isRecordingMode=true| RT
    RT -->|startRecording| ARS
    ARS -->|Stream<Amplitude>| RT
    RT -->|onFinished(tempPath)| BP
    BP -->|createSample(filePaths, 'audio')| BS
    BS -->|masterKey present?| ES
    ES -->|compute() isolate| MEDIA
    BS -->|no masterKey| MEDIA
    BS -->|Block entry| HIVE
    ARS -->|.m4a raw file| TEMP
```

### Flux de sauvegarde atomique

```mermaid
sequenceDiagram
    participant UI as RecorderToolbar
    participant BP as BlockPage
    participant BS as BlockService
    participant ES as EncryptionService
    participant FS as FileSystem

    UI->>BP: onFinished(tempPath)
    BP->>BS: createSample([tempPath], 'audio', parentId)
    BS->>BS: getMasterKeyForBlock(parentId)
    alt masterKey présente
        BS->>ES: encryptFileWithKey(tempPath, masterKey)
        ES->>FS: compute(_aesEncryptCompute) → .m4a.enc
        ES-->>BS: encryptedPath
        BS->>FS: delete(tempPath)
        BS->>HIVE: createBlock(metadata: {filePaths: [encryptedPath]})
    else pas de masterKey
        BS->>FS: copy(tempPath → media/uuid.m4a)
        BS->>HIVE: createBlock(metadata: {filePaths: [destPath]})
    end
    BS-->>BP: sampleId
    BP->>BP: _loadData()
    BP->>UI: setState(_isRecordingMode = false)
```

---

## Components and Interfaces

### AudioRecordingService

Fichier : `lib/services/audio_recording_service.dart`

```dart
class AudioRecordingService {
  final AudioRecorder _audioRecorder = AudioRecorder();
  String? _tempPath;

  /// Vérifie et demande la permission microphone.
  /// Retourne true si accordée.
  Future<bool> checkPermission() async;

  /// Démarre l'enregistrement dans un fichier .m4a temporaire.
  /// Lance une Exception si la permission est refusée.
  Future<void> startRecording() async;

  /// Stream d'amplitude mis à jour toutes les 50 ms.
  Stream<Amplitude> getAmplitudeStream();

  /// Suspend l'enregistrement (fichier temporaire conservé).
  Future<void> pause() async;

  /// Reprend l'enregistrement dans le même fichier temporaire.
  Future<void> resume() async;

  /// Finalise le fichier .m4a et retourne son chemin absolu.
  /// Le fichier temporaire brut doit être supprimé par l'appelant après traitement.
  Future<String?> stopRecording() async;

  /// Arrête l'enregistrement et supprime le fichier temporaire du disque.
  Future<void> cancelRecording() async;

  void dispose();
}
```

**Décisions de conception :**
- `stopRecording()` retourne le chemin brut sans supprimer le fichier — la suppression est de la responsabilité de `BlockService` après chiffrement/copie (règle d'atomicité).
- `cancelRecording()` supprime le fichier lui-même car aucun traitement aval n'est attendu.
- Le stream d'amplitude utilise `_audioRecorder.onAmplitudeChanged(Duration(milliseconds: 50))` — pas de polling manuel.

---

### RecorderToolbar (AudioRecorderToolbar)

Fichier : `lib/widgets/audio_recorder_toolbar.dart`

```dart
class AudioRecorderToolbar extends StatefulWidget {
  /// Appelé quand l'utilisateur appuie sur Stop.
  /// [filePath] est le chemin du fichier .m4a brut, ou null si annulé.
  final Function(String? filePath) onFinished;

  /// Appelé quand l'utilisateur appuie sur ×.
  final VoidCallback onCancel;

  /// Couleur d'accent du bloc parent pour les barres de visualisation.
  final Color? accentColor;

  const AudioRecorderToolbar({
    super.key,
    required this.onFinished,
    required this.onCancel,
    this.accentColor,
  });
}
```

**Structure interne `_AudioRecorderToolbarState` :**

| Champ | Type | Rôle |
|---|---|---|
| `_recordingService` | `AudioRecordingService` | Instance locale du service |
| `_isProcessing` | `bool` | Désactive les boutons pendant le traitement |
| `_isPaused` | `bool` | Bascule l'icône Pause/Reprendre |
| `_secondsElapsed` | `int` | Compteur pour le timer MM:SS |
| `_timer` | `Timer?` | Ticker 1 Hz pour le timer |

**Layout (Row, hauteur 56 dp) :**
```
[ × ] [ MM:SS ] [ ═══ waveform ═══ ] [ ⏸/▶ ] [ ■ ]
```

- `×` → `_cancel()` → `cancelRecording()` → `onCancel()`
- `MM:SS` → `_formatTime(_secondsElapsed)` — monospace, mis à jour par `_timer`
- Waveform → `StreamBuilder<Amplitude>` → `CustomPainter` ou `AnimatedContainer` bars
- `⏸/▶` → `_togglePause()` — bascule `_isPaused`
- `■` (rouge) → `_stopAndSave()` → `stopRecording()` → `onFinished(path)`

**Gestion des erreurs dans `_startRecording()` :**
```dart
Future<void> _startRecording() async {
  try {
    await _recordingService.startRecording();
    _startTimer();
  } catch (e) {
    widget.onCancel(); // ferme la toolbar
    // L'erreur SnackBar est affichée par BlockPage via onCancel + flag
  }
}
```

> Note : la couleur d'accent (`accentColor`) est passée en paramètre et utilisée pour coloriser les barres de la visualisation. Si null, fallback sur `Colors.purpleAccent`.

---

### Intégration dans BlockPage

Fichier : `lib/pages/block_page.dart`

**État ajouté :**
```dart
bool _isRecordingMode = false;  // déjà présent
// Pas de _recorderService ici — le service est instancié dans AudioRecorderToolbar
```

**Point d'entrée — menu contextuel du bouton microphone :**

Le `PopupMenuButton` existant dans `_buildMediaToolbar()` expose déjà les deux options `'import'` et `'record'`. Aucune modification structurelle n'est nécessaire — seul le passage de `accentColor` à `AudioRecorderToolbar` est à ajouter.

**Passage de l'accentColor :**
```dart
AudioRecorderToolbar(
  accentColor: safeBlock.accentColor != null
      ? Color(safeBlock.accentColor!)
      : null,
  onFinished: (path) async { ... },
  onCancel: () => setState(() => _isRecordingMode = false),
)
```

**Flux `onFinished` dans `_buildQuickInput` :**
```dart
onFinished: (path) async {
  setState(() => _isRecordingMode = false);
  if (path == null) return;
  try {
    await context.read<BlockService>().createSample(
      filePaths: [path],
      mediaType: 'audio',
      parentId: parentId,
    );
    // createSample gère déjà la suppression du fichier temporaire
    if (mounted) await _loadData();
  } on FolderLockedException {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Dossier verrouillé. Déverrouillez-le d\'abord.')),
    );
  } catch (e) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Erreur lors de la sauvegarde : $e')),
    );
  }
},
```

---

### Visualisation d'amplitude (WaveformPainter)

La visualisation utilise un `StreamBuilder<Amplitude>` avec des `AnimatedContainer` (approche actuelle) ou un `CustomPainter` pour plus de contrôle.

**Approche retenue : `AnimatedContainer` bars (déjà implémenté)**

```dart
// 8 barres avec variance fixe pour simuler un spectre
final variances = [0.4, 0.7, 1.0, 0.8, 0.5, 0.9, 0.6, 0.3];
// normalized = ((ampValue + 40) / 40).clamp(0.0, 1.0)
// hauteur = 4 + (normalized * variance * 28)  → range [4, 32] dp
```

La couleur des barres utilise `accentColor ?? Colors.purpleAccent` avec opacité 0.8. En pause, les barres passent à `Colors.white24`.

---

## Data Models

Aucun nouveau modèle de données n'est introduit. Le dictaphone réutilise les structures existantes :

### Sample (Block avec metadata audio)

```dart
// Block existant dans Hive
Block {
  id: String,           // UUID
  content: '',          // vide pour les samples
  type: BlockType.note,
  parentId: String,     // ID du bloc parent
  layoutMode: 'standard',
  metadata: {
    'filePaths': ['path/to/file.m4a'],   // ou .m4a.enc si chiffré
    'mediaType': 'audio',
  },
  isEncrypted: false,   // le chiffrement est au niveau fichier, pas du bloc
}
```

### Fichiers produits

| Contexte | Fichier temporaire | Fichier final |
|---|---|---|
| Dossier non scellé | `tmp/pek_voice_<ts>.m4a` | `media/<uuid>.m4a` |
| Dossier scellé | `tmp/pek_voice_<ts>.m4a` | `media/<uuid>.m4a.enc` |

Le fichier temporaire est **toujours supprimé** après traitement (succès ou annulation).

### Nouveaux fichiers à créer / modifier

| Fichier | Action | Description |
|---|---|---|
| `lib/services/audio_recording_service.dart` | Modifier | Ajouter gestion d'erreur permission, compléter cancelRecording |
| `lib/widgets/audio_recorder_toolbar.dart` | Modifier | Ajouter paramètre `accentColor`, améliorer gestion d'erreur |
| `lib/pages/block_page.dart` | Modifier | Passer `accentColor` à `AudioRecorderToolbar`, gérer FolderLockedException |

Aucun nouveau fichier n'est nécessaire — les deux fichiers principaux existent déjà.

---

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system — essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

### Property 1: Timer format is always MM:SS

*For any* non-negative integer number of elapsed seconds, `_formatTime(seconds)` should return a string matching the pattern `^\d{2}:\d{2}$` where the minutes and seconds values are arithmetically correct.

**Validates: Requirements 2.2**

---

### Property 2: Permission denied always throws

*For any* call to `AudioRecordingService.startRecording()` when microphone permission is denied, the method should throw an exception and no recording file should be created in the temp directory.

**Validates: Requirements 3.2**

---

### Property 3: Pause then resume is a round trip

*For any* active recording session, calling `pause()` followed by `resume()` should result in the recording continuing in the same temp file path, with the file still existing on disk.

**Validates: Requirements 3.6**

---

### Property 4: Cancel always deletes the temp file

*For any* recording session where `cancelRecording()` is called, the temp `.m4a` file that was created by `startRecording()` should no longer exist on disk after cancellation completes.

**Validates: Requirements 3.8**

---

### Property 5: Sealed folder always encrypts before persisting

*For any* audio file and any sealed folder with a MasterKey present in RAM, calling `createSample()` should result in the file stored in Hive having a `.enc` extension, and the original temp file should be deleted.

**Validates: Requirements 4.2, 4.5**

---

### Property 6: Non-sealed folder never encrypts

*For any* audio file saved to a block that does not belong to a sealed folder, calling `createSample()` should result in the file stored in Hive having a `.m4a` extension (no `.enc` suffix).

**Validates: Requirements 4.3**

---

### Property 7: Encryption failure is atomic — no ghost entry

*For any* scenario where `EncryptionService.encryptFileWithKey()` throws an exception, `createSample()` should propagate the exception and no new Block entry should be created in the Hive box.

**Validates: Requirements 4.4, 6.2**

---

### Property 8: Recording mode resets to false after any terminal action

*For any* terminal action (stop+save success, stop+save failure, cancel), `_isRecordingMode` in `_BlockPageState` should be `false` after the action completes.

**Validates: Requirements 5.3**

---

### Property 9: Locked folder throws FolderLockedException

*For any* sealed folder whose MasterKey is absent from `_unlockedFolderKeys` in RAM, calling `createSample()` with a file targeting that folder should throw a `FolderLockedException` and leave the Hive box unchanged.

**Validates: Requirements 6.4**

---

## Error Handling

| Scénario | Comportement attendu |
|---|---|
| Permission microphone refusée | `startRecording()` lève `Exception('Microphone permission not granted')` → `AudioRecorderToolbar._startRecording()` appelle `onCancel()` → `BlockPage` affiche un `SnackBar` |
| Erreur matérielle (micro indisponible) | Même flux que permission refusée |
| Chiffrement échoue (`encryptFileWithKey` throws) | `createSample()` propage l'exception → aucune entrée Hive → `BlockPage` affiche `SnackBar` d'erreur |
| Dossier verrouillé (`MasterKey` absente) | `createSample()` lève `FolderLockedException` → `BlockPage` affiche `SnackBar` demandant de déverrouiller |
| Fichier temporaire introuvable | `createSample()` lève `Exception('Fichier source introuvable')` → `BlockPage` affiche `SnackBar` |
| Annulation pendant le traitement | `_isProcessing = true` désactive les boutons → `cancelRecording()` supprime le fichier → `onCancel()` |

**Règle d'atomicité :** `createSample()` ne crée jamais d'entrée Hive si le traitement du fichier (chiffrement ou copie) échoue. L'ordre est toujours : traiter le fichier → écrire dans Hive.

---

## Testing Strategy

### Dual Testing Approach

Les tests sont organisés en deux couches complémentaires :

**Unit tests** — cas spécifiques, exemples, conditions d'erreur :
- Vérifier que `_formatTime(0)` retourne `'00:00'`
- Vérifier que `_formatTime(90)` retourne `'01:30'`
- Vérifier que le menu contextuel contient exactement deux items
- Vérifier que `_isRecordingMode` passe à `true` après sélection de « Enregistrer »
- Vérifier que `AudioRecorderToolbar` apparaît dans le widget tree quand `_isRecordingMode = true`
- Vérifier qu'aucun dialog n'est affiché après une sauvegarde réussie
- Vérifier que le bouton de soumission est désactivé pendant l'enregistrement

**Property-based tests** — propriétés universelles sur tous les inputs :
- Chaque propriété listée dans la section Correctness Properties ci-dessus
- Bibliothèque recommandée : [`fast_check`](https://pub.dev/packages/fast_check) (Dart) ou `dart_test` avec générateurs manuels
- Minimum 100 itérations par test de propriété

### Property Test Configuration

Chaque test de propriété doit être annoté avec un commentaire de traçabilité :

```dart
// Feature: secure-dictaphone, Property 1: Timer format is always MM:SS
test('formatTime produces valid MM:SS for any seconds value', () {
  // run 100+ iterations with random non-negative integers
});
```

### Tests prioritaires

1. **Property 7 (atomicité)** — le plus critique : simuler un échec de `encryptFileWithKey` et vérifier que Hive reste inchangé.
2. **Property 5 (chiffrement sealed)** — vérifier que le chemin final se termine par `.enc`.
3. **Property 4 (cancel supprime le fichier)** — vérifier l'absence du fichier sur disque.
4. **Property 2 (permission denied throws)** — mocker `Permission.microphone.request()`.
5. **Property 1 (timer format)** — test pur, pas de dépendances.
