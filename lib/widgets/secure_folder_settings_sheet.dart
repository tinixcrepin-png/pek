import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:local_auth/local_auth.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'dart:math';

import '../services/block_service.dart';
import '../services/biometric_service.dart';
import '../models/idea_folder_model.dart';
import '../utils/crypto_utils.dart';
import '../utils/word_list.dart';

class SecureFolderSettingsSheet extends StatefulWidget {
  final IdeaFolder folder;

  const SecureFolderSettingsSheet({Key? key, required this.folder}) : super(key: key);

  static void show(BuildContext context, IdeaFolder folder) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SecureFolderSettingsSheet(folder: folder),
    );
  }

  @override
  _SecureFolderSettingsSheetState createState() => _SecureFolderSettingsSheetState();
}

class _SecureFolderSettingsSheetState extends State<SecureFolderSettingsSheet> {
  final LocalAuthentication _auth = LocalAuthentication();
  bool _canCheckBiometrics = false;
  late bool _useBiometrics;

  // Using centralized WordList

  @override
  void initState() {
    super.initState();
    _useBiometrics = widget.folder.isBiometricEnabled;
    _initBiometrics();
  }

  Future<void> _initBiometrics() async {
    final canAuth = await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
    if (mounted) {
      setState(() {
        _canCheckBiometrics = canAuth;
      });
    }
  }

  void _toggleBiometrics(bool value) async {
    final blockService = context.read<BlockService>();
    final success = await BiometricService.runInternal(() => _auth.authenticate(
      localizedReason: "Confirmez votre identité pour modifier ce paramètre",
      persistAcrossBackgrounding: true,
      biometricOnly: false,
    ));
    if (!success) return;

    final currentFolder = blockService.foldersBox.get(widget.folder.id);
    if (currentFolder != null) {
      final updated = currentFolder.copyWith(isBiometricEnabled: value);
      await blockService.foldersBox.put(updated.id, updated);
      setState(() {
        _useBiometrics = value;
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Paramètre mis à jour")));
    }
  }

  void _generateNewBackupPhrase() async {
    final success = await BiometricService.runInternal(() => _auth.authenticate(
      localizedReason: "Autorisez la génération d'une nouvelle phrase",
      persistAcrossBackgrounding: true,
      biometricOnly: false,
    ));
    if (!success) return;

    final blockService = context.read<BlockService>();
    final currentFolder = blockService.foldersBox.get(widget.folder.id);
    final masterKey = blockService.getUnlockedMasterKey(widget.folder.id);
    
    if (masterKey == null) {
       if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Erreur: Clé maître indisponible.")));
       return;
    }

    final rand = Random.secure();
    final words = <String>{};
    while(words.length < 12) {
      words.add(WordList.french2048[rand.nextInt(WordList.french2048.length)]);
    }
    final newPhrase = words.toList().join(" ");
    
    if (currentFolder != null && currentFolder.cryptoSalt != null) {
      final recoveryHash = CryptoUtils.hashSecret(newPhrase, currentFolder.cryptoSalt!);
      final encryptedMasterKeyByWords = CryptoUtils.encryptMasterKey(masterKey, newPhrase, currentFolder.cryptoSalt!);
      
      final updated = currentFolder.copyWith(
        recoveryHash: recoveryHash,
        encryptedMasterKeyByWords: encryptedMasterKeyByWords
      );
      await blockService.foldersBox.put(updated.id, updated);
      
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E1E1E),
          title: const Text("Nouvelle Phrase de Secours", style: TextStyle(color: Colors.orangeAccent)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text("Notez ces mots. L'ancienne phrase ne fonctionnera plus.", style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(8)),
                child: Text(newPhrase, style: const TextStyle(color: Colors.white, fontSize: 16, fontFamily: 'monospace')),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("J'ai noté les mots", style: TextStyle(color: Colors.white)),
            ),
          ],
        )
      );
    }
  }

  void _changePassword() {
    final oldPassCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text("Modifier le mot de passe", style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: oldPassCtrl, obscureText: true, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: "Ancien mot de passe", labelStyle: TextStyle(color: Colors.white54))),
            const SizedBox(height: 8),
            TextField(controller: newPassCtrl, obscureText: true, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: "Nouveau mot de passe", labelStyle: TextStyle(color: Colors.white54))),
            const SizedBox(height: 8),
            const Text("Le contenu du dossier n'aura pas besoin d'être rechiffré.", style: TextStyle(color: Colors.greenAccent, fontSize: 12)),
          ],
        ),
        actions: [
           TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Annuler")),
           ElevatedButton(
             style: ElevatedButton.styleFrom(backgroundColor: Colors.orangeAccent, foregroundColor: Colors.black),
             onPressed: () async {
                final oldPass = oldPassCtrl.text;
                final newPass = newPassCtrl.text;
                if (newPass.length < 4) {
                   ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Le nouveau mot de passe est trop court")));
                   return;
                }
                final blockService = context.read<BlockService>();
                final folder = blockService.foldersBox.get(widget.folder.id);
                if (folder == null || folder.cryptoSalt == null) return;
                
                final oldHash = CryptoUtils.hashPassword(oldPass, folder.cryptoSalt!);
                if (oldHash != folder.passwordHash) {
                   ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Ancien mot de passe incorrect")));
                   return;
                }
                
                Navigator.pop(ctx);
                _executePasswordChange(newPass);
             },
             child: const Text("Confirmer"),
           )
        ],
      )
    );
  }
  
  void _executePasswordChange(String newPassword) async {
     // Show loading dialog
     showDialog(
       context: context, barrierDismissible: false,
       builder: (_) => const Center(child: CircularProgressIndicator())
     );
     
     final blockService = context.read<BlockService>();
     final masterKey = blockService.getUnlockedMasterKey(widget.folder.id);
     
     if (masterKey == null) {
        Navigator.pop(context);
        return;
     }

     final currentFolder = blockService.foldersBox.get(widget.folder.id);
     if (currentFolder != null && currentFolder.cryptoSalt != null) {
        final newHash = CryptoUtils.hashSecret(newPassword, currentFolder.cryptoSalt!);
        final newEncryptedMasterKeyByPin = CryptoUtils.encryptMasterKey(masterKey, newPassword, currentFolder.cryptoSalt!);

        final updatedFolder = currentFolder.copyWith(
           passwordHash: newHash,
           encryptedMasterKeyByPin: newEncryptedMasterKeyByPin,
        );
        
        await blockService.foldersBox.put(updatedFolder.id, updatedFolder);
     }
     
     if (!mounted) return;
     Navigator.pop(context); // close loading
     ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Mot de passe modifié avec succès.")));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(top: BorderSide(color: Colors.white.withOpacity(0.1))),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        top: 24,
        left: 24,
        right: 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
           Row(
            children: [
              const Icon(LucideIcons.settings, color: Colors.white, size: 28),
              const SizedBox(width: 12),
              const Text("Paramètres du Coffre", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
              const Spacer(),
              IconButton(icon: const Icon(LucideIcons.x, color: Colors.white54), onPressed: () => Navigator.pop(context)),
            ],
          ),
          const SizedBox(height: 24),
          
          if (_canCheckBiometrics) ...[
             SwitchListTile(
               title: const Text("Déverrouillage Biométrique", style: TextStyle(color: Colors.white)),
               subtitle: const Text("FaceID ou Empreinte", style: TextStyle(color: Colors.white54)),
               value: _useBiometrics,
               activeColor: Colors.greenAccent,
               onChanged: _toggleBiometrics,
               contentPadding: EdgeInsets.zero,
             ),
             const Divider(color: Colors.white10),
          ],
          
          ListTile(
             contentPadding: EdgeInsets.zero,
             leading: const Icon(LucideIcons.key, color: Colors.orangeAccent),
             title: const Text("Modifier le mot de passe / PIN", style: TextStyle(color: Colors.white)),
             trailing: const Icon(LucideIcons.chevronRight, color: Colors.white24),
             onTap: _changePassword,
          ),
          const Divider(color: Colors.white10),
          
          ListTile(
             contentPadding: EdgeInsets.zero,
             leading: const Icon(LucideIcons.shieldAlert, color: Colors.lightBlueAccent),
             title: const Text("Regénérer phrase de secours", style: TextStyle(color: Colors.white)),
             subtitle: const Text("Annule l'ancienne phrase", style: TextStyle(color: Colors.white54)),
             trailing: const Icon(LucideIcons.chevronRight, color: Colors.white24),
             onTap: _generateNewBackupPhrase,
          ),
          
          // "Validate Now" — only shown during grace period (< 24h and not yet validated)
          Builder(builder: (ctx) {
            final blockService = context.read<BlockService>();
            final latestFolder = blockService.foldersBox.get(widget.folder.id);
            if (latestFolder == null || latestFolder.isValidated) return const SizedBox.shrink();
            return Column(children: [
              const Divider(color: Colors.white10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(LucideIcons.shieldCheck, color: Colors.greenAccent),
                title: const Text("Valider le mot de passe maintenant", style: TextStyle(color: Colors.greenAccent)),
                subtitle: const Text("Scelle le coffre immédiatement sans attendre 24h", style: TextStyle(color: Colors.white54)),
                trailing: const Icon(LucideIcons.chevronRight, color: Colors.white24),
                onTap: () => _validateNow(context, blockService),
              ),
            ]);
          }),
        ],
      ),
    );
  }

  void _validateNow(BuildContext context, BlockService blockService) async {
    // First: biometric confirmation
    final bool didAuth = await BiometricService.runInternal(() => _auth.authenticate(
      localizedReason: "Confirmez votre identité pour valider le coffre",
      persistAcrossBackgrounding: true,
      biometricOnly: false,
    ));
    if (!didAuth || !mounted) return;

    // Then: PIN entry dialog
    final pinCtrl = TextEditingController();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dCtx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text("Saisir le code pour valider", style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: pinCtrl,
          autofocus: true,
          obscureText: true,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: "Votre PIN / mot de passe",
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true, fillColor: Colors.white10,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text("Annuler", style: TextStyle(color: Colors.white38))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.greenAccent, foregroundColor: Colors.black),
            onPressed: () {
              final success = blockService.validateAndSeal(widget.folder.id, pinCtrl.text);
              Navigator.pop(dCtx);
              if (success) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("✅ Coffre validé et scellé. La biométrie est maintenant active.")));
                Navigator.pop(context); // close settings sheet
              } else {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Code incorrect.")));
              }
            },
            child: const Text("Confirmer"),
          ),
        ],
      ),
    );
  }
}
