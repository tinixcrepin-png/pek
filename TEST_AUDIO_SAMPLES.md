# 🧪 Guide de Test : Échantillons Audio Scellés

## Prérequis
- ✅ App compilée avec `just_audio` ajouté
- ✅ Dossier scellé créé avec mot de passe
- ✅ Fichier audio disponible (MP3, WAV, etc.)

## Scénarios de Test

### 1. Ajout d'un Fichier Audio

**Étapes**:
1. Ouvrir une pensée dans un dossier scellé
2. Cliquer sur le menu vert (point vert)
3. Sélectionner "Ajouter un audio"
4. Choisir un fichier audio
5. Vérifier que le fichier est ajouté

**Résultat attendu**:
- ✅ Message "Fichier audio ajouté !"
- ✅ Lecteur audio s'affiche
- ✅ Fichier est crypté (extension .enc)

### 2. Lecture d'un Fichier Audio Crypté

**Étapes**:
1. Ouvrir une pensée avec un fichier audio
2. Vérifier que le lecteur s'affiche
3. Cliquer sur le bouton Play
4. Écouter le son

**Résultat attendu**:
- ✅ Lecteur affiche "Chargement..." puis l'interface
- ✅ Bouton Play change en Pause
- ✅ Forme d'onde se remplit progressivement
- ✅ Temps s'affiche correctement
- ✅ Son est audible

**Logs attendus**:
```
DEBUG: [AudioPlayer] Initializing audio: /path/to/file.enc
DEBUG: [AudioPlayer] Using encrypted audio stream
DEBUG: [AudioStream] Requesting bytes 0-4096 from encrypted file
DEBUG: [AudioStream] Decrypted 1234567 bytes
```

### 3. Pause et Reprise

**Étapes**:
1. Lancer la lecture
2. Cliquer sur Pause
3. Cliquer sur Play

**Résultat attendu**:
- ✅ Bouton change de Play à Pause
- ✅ Lecture s'arrête
- ✅ Lecture reprend à partir du même point

### 4. Navigation dans la Timeline

**Étapes**:
1. Lancer la lecture
2. Attendre quelques secondes
3. Cliquer sur la barre de progression
4. Vérifier que la lecture continue

**Résultat attendu**:
- ✅ Position se met à jour
- ✅ Lecture continue sans interruption
- ✅ Temps affiché correctement

### 5. Fichier Audio Non-Crypté

**Étapes**:
1. Ajouter un fichier audio à une pensée **non-scellée**
2. Vérifier que le lecteur s'affiche
3. Lancer la lecture

**Résultat attendu**:
- ✅ Lecteur fonctionne normalement
- ✅ Pas de message d'erreur
- ✅ Son est audible

### 6. Gestion des Erreurs

**Cas 1: Fichier manquant**
- Supprimer le fichier audio
- Ouvrir la pensée
- Résultat: ❌ Icône d'erreur avec message

**Cas 2: Clé manquante**
- Créer un échantillon audio dans un dossier scellé
- Verrouiller le dossier
- Ouvrir la pensée
- Résultat: ❌ Icône d'erreur (clé non disponible)

**Cas 3: Fichier corrompu**
- Modifier le fichier .enc
- Ouvrir la pensée
- Résultat: ❌ Icône d'erreur (déchiffrement échoué)

## Vérifications de Sécurité

### 1. Fichier Jamais Déchiffré sur Disque
```bash
# Avant la lecture
ls -la /data/user/0/com.antigravity.external_brain/cache/
# Vérifier que seul le fichier .enc existe

# Pendant la lecture
# Vérifier qu'aucun fichier .mp3 n'est créé

# Après la lecture
# Vérifier qu'aucun fichier temporaire n'existe
```

### 2. Clé Correctement Récupérée
Chercher dans les logs:
```
DEBUG: ✅ Got encryption key for block [block_id]
DEBUG: Folder ID: [folder_id], Has password hash: true
```

### 3. Déchiffrement en Mémoire
Chercher dans les logs:
```
DEBUG: [AudioStream] Decrypted 1234567 bytes
```

## Checklist de Déploiement

- [ ] Logs montrent "Initializing audio"
- [ ] Lecteur s'affiche sans erreur
- [ ] Bouton Play/Pause fonctionne
- [ ] Forme d'onde se remplit
- [ ] Temps s'affiche correctement
- [ ] Son est audible
- [ ] Pas de fichier déchiffré sur disque
- [ ] Pas de crash lors de la lecture
- [ ] Erreurs affichées clairement

## Performance

### Métriques à Vérifier
- **Temps d'initialisation**: < 2 secondes
- **Consommation mémoire**: < 50 MB pour fichier 10 MB
- **Fluidité UI**: Pas de lag lors de la lecture

### Fichiers de Test
- Petit: 1 MB (MP3 128 kbps)
- Moyen: 10 MB (MP3 320 kbps)
- Grand: 50 MB (WAV non-compressé)

## Rollback en Cas de Problème

Si les fichiers audio ne fonctionnent pas:
1. Vérifier que `just_audio` est bien ajouté à pubspec.yaml
2. Vérifier que `AudioStreamService` est bien importé
3. Vérifier que la clé de déchiffrement est correcte
4. Ajouter des logs supplémentaires dans `_buildAudioPlayer()`

## Notes

- Les fichiers audio cryptés occupent le même espace que les fichiers non-cryptés
- La lecture en streaming réduit la consommation mémoire
- Le déchiffrement initial peut prendre 1-2 secondes pour gros fichiers
