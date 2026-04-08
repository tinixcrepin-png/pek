# ⚡ Quick Fix Reference - Échantillons Scellés

## Le Problème en 30 Secondes
Images bloquées sur spinner → Clé de déchiffrement incorrecte

## La Solution en 30 Secondes
Utiliser `folder.passwordHash` au lieu de `parent.id.substring(0, 8)`

## Code Avant/Après

### ❌ AVANT (Incorrect)
```dart
final encryptionKey = parent.folderId! + (parent.id.substring(0, 8));
```

### ✅ APRÈS (Correct)
```dart
final folder = _blockService.foldersBox.get(parent.folderId);
final encryptionKey = folder.id + (folder.passwordHash ?? '');
```

## Pourquoi Ça Marche
1. **Chiffrement** (createSample) : `folder.id + passwordHash`
2. **Déchiffrement** (sample_item) : Doit utiliser la MÊME clé
3. **Avant** : Utilisait une clé différente → Déchiffrement échouait
4. **Après** : Utilise la même clé → Déchiffrement réussit

## Fichier Modifié
- `lib/widgets/sample_item.dart`
  - Méthode `_getEncryptionKeyForBlock()` (ligne ~380)
  - Méthode `_getEncryptionKeyForImage()` (ligne ~772)

## Vérification Rapide
```bash
# Chercher dans les logs
"✅ Encryption key obtained"  # ✅ Bon
"No encryption key available"  # ❌ Mauvais
```

## Impact
- ✅ Images s'affichent
- ✅ Pas de spinner infini
- ✅ Cache fonctionne
- ✅ Galerie fonctionne

## Rollback
Si problème : Revenir à la version précédente de `sample_item.dart`
