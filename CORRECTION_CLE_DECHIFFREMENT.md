# 🔧 CORRECTION CRITIQUE : Clé de Déchiffrement des Échantillons Scellés

## Problème Identifié
Les images des échantillons dans les dossiers scellés restaient bloquées sur l'indicateur de chargement car la clé de déchiffrement était **dérivée incorrectement**.

### Cause Racine
Dans `lib/widgets/sample_item.dart`, la méthode `_getEncryptionKeyForBlock()` dérivait la clé comme :
```dart
// ❌ INCORRECT
final encryptionKey = parent.folderId! + (parent.id.substring(0, 8));
```

Mais dans `lib/services/block_service.dart`, la clé était créée comme :
```dart
// ✅ CORRECT
final encryptionKey = folder.id + (folder.passwordHash ?? '');
```

**Mismatch** : La clé utilisée pour déchiffrer ne correspondait pas à celle utilisée pour chiffrer.

## Solution Appliquée

### 1. Correction de `_getEncryptionKeyForBlock()` (SampleItem)
```dart
Future<String?> _getEncryptionKeyForBlock() async {
  try {
    // Récupérer le bloc parent
    if (widget.block.parentId == null || widget.block.parentId == 'root') {
      return null;
    }

    final parent = _blockService.getBlockSync(widget.block.parentId!);
    if (parent == null || parent.folderId == null) {
      return null;
    }

    // ✅ ACCÉDER AU DOSSIER RÉEL VIA foldersBox
    final folder = _blockService.foldersBox.get(parent.folderId);
    if (folder == null || !folder.isSecure) {
      return null;
    }

    // ✅ DÉRIVER LA CLÉ EXACTEMENT COMME DANS createSample
    final encryptionKey = folder.id + (folder.passwordHash ?? '');
    
    return encryptionKey;
  } catch (e) {
    print('ERROR: Failed to get encryption key: $e');
    return null;
  }
}
```

### 2. Correction de `_getEncryptionKeyForImage()` (GalleryViewer)
Même correction appliquée pour la galerie d'images.

## Changements Clés

| Avant | Après |
|-------|-------|
| `parent.id.substring(0, 8)` | `folder.passwordHash ?? ''` |
| Pas d'accès au dossier réel | Accès via `_blockService.foldersBox.get()` |
| Clé dérivée incorrectement | Clé dérivée identiquement à `createSample()` |

## Logging Amélioré
Ajout de logs détaillés pour déboguer :
- ✅ Vérification du parent et du dossier
- ✅ Confirmation que le dossier est `isSecure`
- ✅ Affichage du `folder.id` et présence du `passwordHash`
- ❌ Messages d'erreur clairs si quelque chose manque

## Résultat Attendu
✅ Les images des échantillons scellés devraient maintenant se déchiffrer correctement
✅ Le cache évite les re-déchiffrements inutiles
✅ Les erreurs sont affichées clairement (pas de spinner infini)

## Fichiers Modifiés
- `lib/widgets/sample_item.dart` : Correction des deux méthodes de dérivation de clé

## Prochaines Étapes
1. Tester l'affichage des images dans un dossier scellé
2. Vérifier les logs pour confirmer que la clé est correctement récupérée
3. Tester la galerie avec navigation entre images
4. Vérifier que le cache fonctionne (pas de re-déchiffrement)
