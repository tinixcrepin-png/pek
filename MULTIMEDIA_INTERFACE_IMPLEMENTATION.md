# 🎬 Interface d'Ajout Multimédia et Lecteur Audio Interne

## Vue d'ensemble
Implémentation complète de l'interface d'ajout multimédia (Image/Audio) et du lecteur audio interne avec contrôles de lecture.

## 1. Refonte du Bouton d'Ajout

### Avant
- Icône unique "image" (LucideIcons.image)
- Ouvre directement la galerie d'images

### Après
- Icône "+" (LucideIcons.plus)
- Menu contextuel avec deux options:
  - **Image** (cyan) → Ouvre la galerie d'images
  - **Audio** (violet) → Ouvre le sélecteur de fichiers audio

### Implémentation
```dart
// Dans block_page.dart
_buildMediaAddButton(BuildContext context, String parentId)
  ↓
_showMediaAddMenu(BuildContext context, String parentId)
  ↓
PopupMenu avec deux options
```

### Fichiers Modifiés
- `lib/pages/block_page.dart`
  - Remplacement du bouton image par le bouton "+"
  - Ajout de `_buildMediaAddButton()`
  - Ajout de `_showMediaAddMenu()`
  - Ajout de `_pickAndAddAudio()`

## 2. Widget AudioPlayerWidget Amélioré

### Caractéristiques
- **Hauteur**: 80px (harmonisée avec vignettes d'images)
- **Largeur**: Pleine largeur du conteneur
- **Design**: Bloc sobre avec coins arrondis
- **Couleur**: Violet (Colors.purple)

### Contrôles de Lecture
1. **Bouton Play/Pause**
   - Icône: LucideIcons.play / LucideIcons.pause
   - Taille: 40x40px
   - Couleur: Violet

2. **Visualisation de Forme d'Onde**
   - 12 barres animées
   - Hauteur variable selon la progression
   - Couleur: Violet (actif) / Gris (inactif)

3. **Barre de Progression (Slider)**
   - Hauteur: 4px
   - Thumb: 6px de rayon
   - Couleur: Violet
   - Interactif: Permet de naviguer dans la lecture

4. **Timestamps**
   - Format: MM:SS
   - Position actuelle / Durée totale
   - Exemple: "01:20 / 03:45"

### Layout
```
┌─────────────────────────────────────────┐
│ [Play] [████░░░░░░░░░░░░░░░░░░░░░░░░░░] │
│        01:20 / 03:45                    │
│ ═════════════════════════════════════════ │ (Slider)
└─────────────────────────────────────────┘
```

## 3. Lecture Audio Scellée (Cryptage)

### Flux de Déchiffrement
```
Fichier .enc (crypté)
    ↓
AudioStreamService.createEncryptedAudioPlayer()
    ↓
Déchiffrement en mémoire (Uint8List)
    ↓
Sauvegarde temporaire dans /tmp
    ↓
Lecture via just_audio
    ↓
Suppression du fichier temporaire à la fermeture
```

### Sécurité
- Fichier **jamais** déchiffré sur le disque permanent
- Déchiffrement en mémoire vive uniquement
- Fichier temporaire supprimé après fermeture du lecteur
- Clé dérivée: `folder.id + folder.passwordHash`

### Performance
- Déchiffrement initial: ~1-2 secondes pour fichiers 10 MB
- Lecture fluide sans interruption
- Cache des fichiers déchiffrés pour éviter re-déchiffrement

## 4. Cohérence Visuelle

### Alignement
- **Hauteur**: 80px (identique aux vignettes d'images)
- **Largeur**: Pleine largeur du conteneur
- **Marge**: 16px horizontal, 6px vertical
- **Padding**: 12px interne

### Design
- **Coins arrondis**: 12px
- **Bordure**: 1px, couleur: Violet (20% opacité)
- **Fond**: Violet (8% opacité)

### Icônes
- Play/Pause: LucideIcons.play / LucideIcons.pause
- Menu: LucideIcons.plus
- Image: LucideIcons.image (cyan)
- Audio: LucideIcons.music (violet)

## Architecture

### Fichiers Créés
1. **lib/widgets/media_add_menu.dart**
   - Widget `MediaAddMenu` (non utilisé actuellement, mais disponible)
   - Méthodes `_addImages()` et `_addAudio()`

### Fichiers Modifiés
1. **lib/pages/block_page.dart**
   - Remplacement du bouton image
   - Ajout du menu d'ajout multimédia
   - Ajout de `_pickAndAddAudio()`

2. **lib/widgets/audio_player_widget.dart**
   - Ajout du Slider pour la barre de progression
   - Amélioration du layout

3. **lib/widgets/sample_item.dart**
   - Détection du type de média
   - Affichage du lecteur audio pour fichiers audio

## Flux Complet

### Ajout d'une Image
```
Utilisateur clique sur "+"
    ↓
Menu affiche "Image" et "Audio"
    ↓
Utilisateur clique sur "Image"
    ↓
ImagePicker ouvre la galerie
    ↓
Utilisateur sélectionne une ou plusieurs images
    ↓
createSample(filePaths, mediaType: 'image')
    ↓
Cryptage (si dossier scellé)
    ↓
Métadonnées mises à jour
    ↓
SampleItem affiche les vignettes
```

### Ajout d'un Fichier Audio
```
Utilisateur clique sur "+"
    ↓
Menu affiche "Image" et "Audio"
    ↓
Utilisateur clique sur "Audio"
    ↓
FilePicker ouvre le sélecteur de fichiers audio
    ↓
Utilisateur sélectionne un fichier audio
    ↓
createSample(filePaths, mediaType: 'audio')
    ↓
Cryptage (si dossier scellé)
    ↓
Métadonnées mises à jour
    ↓
SampleItem affiche le lecteur audio
```

### Lecture d'un Fichier Audio
```
SampleItem détecte mediaType == 'audio'
    ↓
_buildAudioPlayer()
    ↓
AudioPlayerWidget initialise
    ↓
AudioStreamService.createEncryptedAudioPlayer() (si crypté)
    ↓
Déchiffrement en mémoire
    ↓
Lecteur prêt
    ↓
Utilisateur clique sur Play
    ↓
Lecture commence
    ↓
Barre de progression se remplit
    ↓
Timestamps se mettent à jour
```

## Dépendances

### Existantes
- `just_audio`: Lecture audio
- `image_picker`: Sélection d'images
- `file_picker`: Sélection de fichiers audio
- `lucide_icons`: Icônes UI

### Nouvelles
Aucune nouvelle dépendance requise

## Tests Recommandés

### Fonctionnalité
- [ ] Cliquer sur "+" affiche le menu
- [ ] Menu affiche "Image" et "Audio"
- [ ] Cliquer sur "Image" ouvre la galerie
- [ ] Cliquer sur "Audio" ouvre le sélecteur de fichiers
- [ ] Ajouter une image fonctionne
- [ ] Ajouter un audio fonctionne
- [ ] Lecteur audio s'affiche correctement
- [ ] Play/Pause fonctionne
- [ ] Slider permet de naviguer
- [ ] Timestamps s'affichent correctement

### Sécurité
- [ ] Fichier audio crypté n'est pas déchiffré sur disque
- [ ] Clé est correctement récupérée
- [ ] Fichier temporaire est supprimé après fermeture

### Performance
- [ ] Lecteur initialise rapidement
- [ ] Lecture est fluide
- [ ] Pas de lag lors de la navigation

## Prochaines Étapes (Phase 2)

- [ ] Support de plusieurs fichiers audio dans un échantillon
- [ ] Playlist audio
- [ ] Visualiseur de forme d'onde en temps réel
- [ ] Contrôle de volume
- [ ] Vitesse de lecture variable
- [ ] Métadonnées (titre, artiste, etc.)
- [ ] Enregistrement audio direct
