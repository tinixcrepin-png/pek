# 🧪 Guide de Test : Affichage des Échantillons Scellés

## Prérequis
- ✅ App compilée et lancée
- ✅ Dossier scellé créé avec mot de passe
- ✅ Images ajoutées à un échantillon dans ce dossier

## Étapes de Test

### 1. Vérifier les Logs (CRITIQUE)
Ouvre la console Flutter et cherche ces messages :

```
DEBUG: ========== DECRYPTION START ==========
DEBUG: Encrypted path: /path/to/file.jpg.enc
DEBUG: File exists check: true
DEBUG: Widget encryption key provided: false
DEBUG: Attempting to get encryption key from block...
DEBUG: ✅ Encryption key obtained (length: XX)
DEBUG: Attempting to decrypt image: /path/to/file.jpg.enc
DEBUG: ✅ Successfully decrypted image (XXXXX bytes)
DEBUG: ✅ Image cached for future use
DEBUG: ========== DECRYPTION END ==========
```

### 2. Vérifier l'Affichage
- [ ] Les images s'affichent dans la grille (pas de spinner infini)
- [ ] Les images sont visibles et correctes
- [ ] Le cache fonctionne (pas de re-déchiffrement au scroll)

### 3. Tester la Galerie
- [ ] Cliquer sur une image pour ouvrir la galerie
- [ ] Vérifier que l'image s'affiche en grand
- [ ] Swiper entre les images
- [ ] Vérifier les logs pour la galerie

### 4. Cas d'Erreur (Debugging)
Si les images ne s'affichent pas, cherche ces messages d'erreur :

```
ERROR: ❌ No encryption key available for /path/to/file.jpg.enc
ERROR: ❌ File does not exist at: /path/to/file.jpg.enc
ERROR: ❌ Decryption returned null
ERROR: ❌ Failed to decrypt image: [error message]
```

## Interprétation des Logs

| Message | Signification | Action |
|---------|---------------|--------|
| `File exists check: false` | Fichier `.enc` n'existe pas | Vérifier le chemin du fichier |
| `No encryption key available` | Clé non trouvée | Vérifier que le dossier est scellé et déverrouillé |
| `Folder is not secure` | Dossier n'est pas marqué `isSecure` | Vérifier la création du dossier scellé |
| `Parent block not found` | Parent du bloc n'existe pas | Vérifier la structure du bloc |

## Checklist de Déploiement

- [ ] Logs montrent "✅ Encryption key obtained"
- [ ] Images s'affichent sans spinner infini
- [ ] Pas de messages d'erreur dans les logs
- [ ] Cache fonctionne (logs montrent "Using cached decrypted image")
- [ ] Galerie fonctionne avec navigation
- [ ] Pas de crash lors du déchiffrement

## Rollback en Cas de Problème

Si les images ne s'affichent toujours pas :
1. Vérifier que `folder.passwordHash` n'est pas null
2. Vérifier que `folder.isSecure` est true
3. Vérifier que le fichier `.enc` existe réellement
4. Ajouter des logs supplémentaires dans `_getEncryptionKeyForBlock()`

## Notes
- Les logs détaillés aident à identifier exactement où le processus échoue
- Le cache évite les re-déchiffrements inutiles (performance)
- Les erreurs sont affichées avec des icônes claires (pas de spinner infini)
