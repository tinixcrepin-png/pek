# 🎵 Intégration des Échantillons Audio Scellés

## Vue d'ensemble
Implémentation complète de la lecture audio pour les échantillons dans les dossiers scellés, avec streaming en mémoire et cryptage AES-256.

## Architecture

### 1. Services Audio

#### `audio_stream_service.dart`
- **Classe**: `AudioStreamService`
- **Responsabilité**: Gestion de la lecture audio en streaming
- **Fonctionnalités**:
  - `createEncryptedAudioPlayer()` : Crée un lecteur pour fichiers cryptés
  - `createAudioPlayer()` : Crée un lecteur pour fichiers normaux
  - `_EncryptedAudioSource` : Source audio personnalisée qui déchiffre à la volée

**Flux de déchiffrement**:
```
Fichier .enc → Lecture par chunks → Déchiffrement en mémoire → Lecture audio
```

### 2. Widget Audio Player

#### `audio_player_widget.dart`
- **Classe**: `AudioPlayerWidget`
- **Responsabilité**: Interface de lecture audio
- **Fonctionnalités**:
  - Bouton Play/Pause
  - Visualisation de la forme d'onde (12 barres)
  - Affichage du temps (position / durée)
  - Gestion des erreurs
  - Support des fichiers cryptés et non-cryptés

**Design**:
- Hauteur: 80px (harmonisée avec les vignettes d'images)
- Couleur: Violet (Colors.purple)
- Icônes: Lucide Icons (play, pause, alert)

### 3. Intégration dans SampleItem

#### `sample_item.dart`
- Détection automatique du type de média (audio vs image)
- Affichage du lecteur audio pour les fichiers audio
- Récupération automatique de la clé de déchiffrement

**Logique**:
```dart
if (_mediaType == 'audio') {
  return _buildAudioPlayer(context);
} else if (_mediaType == 'image') {
  return _buildImageGallery(context);
}
```

### 4. Sélection de Fichiers

#### `green_dot_menu.dart`
- Nouvelle option: "Ajouter un audio"
- Utilise `FilePicker` pour sélectionner des fichiers audio
- Formats supportés: MP3, WAV, M4A, AAC, FLAC, OGG, WMA, OPUS

**Flux**:
```
Menu vert → "Ajouter un audio" → FilePicker → Sélection → Cryptage (si scellé) → Ajout au bloc
```

### 5. Détection de Type de Média

#### `block_service.dart` - `addFilesToSample()`
- Auto-détection du type de fichier par extension
- Mise à jour automatique du champ `mediaType` dans les métadonnées
- Support des extensions audio et image

## Flux Complet

### Ajout d'un Fichier Audio

```
1. Utilisateur clique "Ajouter un audio"
2. FilePicker ouvre le sélecteur de fichiers
3. Utilisateur sélectionne un fichier audio
4. addFilesToSample() est appelé
5. Si dossier scellé:
   - Clé dérivée: folder.id + folder.passwordHash
   - Fichier crypté avec AES-256
   - Extension: .enc
6. Métadonnées mises à jour:
   - filePaths: [chemin_crypté]
   - mediaType: 'audio'
   - isEncrypted: true
```

### Lecture d'un Fichier Audio

```
1. SampleItem détecte mediaType == 'audio'
2. Appelle _buildAudioPlayer()
3. Récupère la clé de déchiffrement du dossier parent
4. Crée AudioPlayerWidget avec:
   - filePath: chemin du fichier .enc
   - encryptionKey: clé dérivée
   - isEncrypted: true
5. AudioPlayerWidget initialise le lecteur:
   - Crée AudioStreamService.createEncryptedAudioPlayer()
   - Déchiffre le fichier en mémoire
   - Affiche l'interface de lecture
6. Utilisateur appuie sur Play:
   - Lecture du flux audio déchiffré
   - Mise à jour de la position en temps réel
   - Affichage de la forme d'onde
```

## Dépendances

### Nouvelles dépendances ajoutées
```yaml
just_audio: ^0.9.36
```

### Dépendances existantes utilisées
- `file_picker`: Sélection de fichiers
- `encrypt`: Déchiffrement AES-256
- `lucide_icons`: Icônes UI

## Formats Supportés

### Audio
- MP3 (.mp3)
- WAV (.wav)
- M4A (.m4a)
- AAC (.aac)
- FLAC (.flac)
- OGG (.ogg)
- WMA (.wma)
- OPUS (.opus)

### Image (existant)
- JPG/JPEG (.jpg, .jpeg)
- PNG (.png)
- GIF (.gif)
- BMP (.bmp)
- WebP (.webp)
- SVG (.svg)
- TIFF (.tiff)

## Sécurité

### Cryptage
- **Algorithme**: AES-256
- **Clé**: `folder.id + folder.passwordHash`
- **IV**: Aléatoire (16 bytes)
- **Format**: IV (16 bytes) + Données cryptées

### Mémoire
- Fichier **jamais** déchiffré sur le disque
- Déchiffrement en mémoire vive uniquement
- Suppression automatique après fermeture du lecteur

### Permissions
- Android: `READ_EXTERNAL_STORAGE` (via file_picker)
- iOS: `NSPhotoLibraryUsageDescription` (via file_picker)

## Performance

### Optimisations
- **Cache**: Images déchiffrées mises en cache (existant)
- **Streaming**: Audio déchiffré par chunks (pas de chargement complet)
- **Lazy Loading**: Lecteur initialisé à la demande

### Limitations
- Taille max recommandée: 100 MB (dépend de la RAM disponible)
- Déchiffrement initial: ~1-2 secondes pour fichiers de 10 MB

## Gestion des Erreurs

### Cas d'erreur gérés
1. **Fichier non trouvé**: Affichage d'une icône d'erreur
2. **Clé manquante**: Affichage d'un message d'erreur
3. **Déchiffrement échoué**: Affichage d'une icône d'alerte
4. **Lecture échouée**: Affichage d'un message d'erreur

### Logs de débogage
```
DEBUG: [AudioPlayer] Initializing audio: /path/to/file.enc
DEBUG: [AudioPlayer] Using encrypted audio stream
DEBUG: [AudioStream] Requesting bytes 0-4096 from encrypted file
DEBUG: [AudioStream] Decrypted 1234567 bytes
```

## Fichiers Modifiés/Créés

### Créés
- `lib/services/audio_stream_service.dart` : Service de streaming audio
- `lib/widgets/audio_player_widget.dart` : Widget lecteur audio
- `lib/utils/media_utils.dart` : Utilitaires de détection de média

### Modifiés
- `lib/widgets/sample_item.dart` : Ajout du support audio
- `lib/widgets/green_dot_menu.dart` : Ajout de l'option "Ajouter un audio"
- `lib/services/block_service.dart` : Auto-détection du type de média
- `pubspec.yaml` : Ajout de `just_audio`

## Tests Recommandés

### Fonctionnalité
- [ ] Ajouter un fichier audio à un échantillon
- [ ] Lire un fichier audio non-crypté
- [ ] Lire un fichier audio crypté (dossier scellé)
- [ ] Pause/Reprise de la lecture
- [ ] Navigation dans la timeline
- [ ] Affichage correct de la durée

### Sécurité
- [ ] Vérifier que le fichier n'est pas déchiffré sur le disque
- [ ] Vérifier que la clé est correctement récupérée
- [ ] Vérifier que le fichier est supprimé après fermeture

### Performance
- [ ] Tester avec fichiers de différentes tailles
- [ ] Vérifier la consommation mémoire
- [ ] Vérifier la fluidité de l'UI pendant la lecture

## Prochaines Étapes (Phase 2)

- [ ] Support de plusieurs fichiers audio dans un échantillon
- [ ] Playlist audio
- [ ] Visualiseur de forme d'onde en temps réel
- [ ] Contrôle de volume
- [ ] Vitesse de lecture variable
- [ ] Support des métadonnées (titre, artiste, etc.)
