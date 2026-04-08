import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:local_auth/local_auth.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'dart:math';
import '../services/block_service.dart';
import '../models/idea_folder_model.dart';
import '../utils/crypto_utils.dart';
import '../utils/word_list.dart';
import '../pages/folder_detail_screen.dart';

class SecureFolderSetupSheet extends StatefulWidget {
  final IdeaFolder folder;

  const SecureFolderSetupSheet({Key? key, required this.folder}) : super(key: key);

  static void show(BuildContext context, IdeaFolder folder) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SecureFolderSetupSheet(folder: folder),
    );
  }

  @override
  _SecureFolderSetupSheetState createState() => _SecureFolderSetupSheetState();
}

class _SecureFolderSetupSheetState extends State<SecureFolderSetupSheet> {
  int _step = 0; // 0: Password, 1: Backup Words, 2: Biometrics & Confirm
  final TextEditingController _passController = TextEditingController();
  final TextEditingController _confirmPassController = TextEditingController();
  
  List<String> _recoveryWords = [];
  bool _canCheckBiometrics = false;
  bool _useBiometrics = false;
  
  // Will use WordList


  @override
  void initState() {
    super.initState();
    _checkBiometrics();
    _generateRecoveryWords();
  }

  Future<void> _checkBiometrics() async {
    final LocalAuthentication auth = LocalAuthentication();
    final canAuthenticateWithBiometrics = await auth.canCheckBiometrics;
    final canAuthenticate = canAuthenticateWithBiometrics || await auth.isDeviceSupported();
    setState(() {
      _canCheckBiometrics = canAuthenticate;
      _useBiometrics = canAuthenticate; // Default to true if available
    });
  }

  void _generateRecoveryWords() {
    final rand = Random.secure();
    final words = <String>{};
    while(words.length < 12) {
      words.add(WordList.french2048[rand.nextInt(WordList.french2048.length)]);
    }
    _recoveryWords = words.toList();
  }

  void _nextStep() {
    if (_step == 0) {
      if (_passController.text.length < 4) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Le mot de passe doit faire au moins 4 caractères")));
        return;
      }
      if (_passController.text != _confirmPassController.text) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Les mots de passe ne correspondent pas")));
        return;
      }
    }
    setState(() {
      _step++;
    });
  }

  Future<void> _finalizeSetup() async {
    final blockService = context.read<BlockService>();
    final password = _passController.text;
    final wordsPhrase = _recoveryWords.join(" ");
    
    // Generate DEK & Salt
    final masterKey = CryptoUtils.generateMasterKey();
    final salt = CryptoUtils.generateSalt();
    
    // Generate Hash for validation
    final passwordHash = CryptoUtils.hashSecret(password, salt);
    final recoveryHash = CryptoUtils.hashSecret(wordsPhrase, salt);

    // Encrypt DEK with KEKs
    final encryptedMasterKeyByPin = CryptoUtils.encryptMasterKey(masterKey, password, salt);
    final encryptedMasterKeyByWords = CryptoUtils.encryptMasterKey(masterKey, wordsPhrase, salt);

    // Load current folder
    final currentFolder = blockService.foldersBox.get(widget.folder.id);
    if (currentFolder == null) return;

    // Grace key: deterministic from folder ID — intentionally weaker, cleared after J+1 validation
    final graceSecret = "grace_${currentFolder.id}";
    final encryptedMasterKeyByGrace = CryptoUtils.encryptMasterKey(masterKey, graceSecret, salt);


    final updatedFolder = currentFolder.copyWith(
       isSecure: true,
       cryptoSalt: salt,
       passwordHash: passwordHash,
       recoveryHash: recoveryHash,
       encryptedMasterKeyByPin: encryptedMasterKeyByPin,
       encryptedMasterKeyByWords: encryptedMasterKeyByWords,
       encryptedMasterKeyByGrace: encryptedMasterKeyByGrace,
       isBiometricEnabled: _useBiometrics,
       requiresValidationAt: DateTime.now().add(const Duration(days: 1)),
       isValidated: false,
    );

    // Save and unlock immediately
    await blockService.foldersBox.put(updatedFolder.id, updatedFolder);
    blockService.unlockFolder(updatedFolder.id, password);
    
    // Convert existing notes to encrypted ones
    final children = await blockService.getChildren(updatedFolder.id);
    for (var child in children) {
        await blockService.updateBlock(child);
    }

    if (!mounted) return;
    Navigator.of(context).pop();
    // Navigate to the folder and trigger the persistent grace dialog
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => FolderDetailScreen(
        folder: updatedFolder,
        parentBlockId: updatedFolder.parentFolderId ?? 'root',
        showGraceDialog: true,
      ),
    ));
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
              const Icon(LucideIcons.shieldCheck, color: Colors.greenAccent, size: 28),
              const SizedBox(width: 12),
              const Text("Sécuriser le Dossier", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
              const Spacer(),
              if (_step > 0)
                IconButton(icon: const Icon(LucideIcons.arrowLeft, color: Colors.white54), onPressed: () => setState(() => _step--)),
            ],
          ),
          const SizedBox(height: 24),
          if (_step == 0) _buildPasswordStep(),
          if (_step == 1) _buildRecoveryStep(),
          if (_step == 2) _buildConfirmationStep(),
        ],
      ),
    );
  }

  Widget _buildPasswordStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("1. Définissez un mot de passe ou PIN", style: TextStyle(color: Colors.white, fontSize: 16)),
        const SizedBox(height: 16),
        TextField(
          controller: _passController,
          obscureText: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: "Mot de passe secret",
            hintStyle: TextStyle(color: Colors.white54),
            border: OutlineInputBorder(),
            filled: true,
            fillColor: Colors.black26,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirmPassController,
          obscureText: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: "Confirmez le mot de passe",
            hintStyle: TextStyle(color: Colors.white54),
            border: OutlineInputBorder(),
            filled: true,
            fillColor: Colors.black26,
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: _nextStep,
            style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
            child: const Text("Suivant", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Widget _buildRecoveryStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("2. Phrase de récupération", style: TextStyle(color: Colors.orangeAccent, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text("Notez ces 12 mots en lieu sûr. Ils sont le SEUL moyen de récupérer vos données en cas d'oubli.", style: TextStyle(color: Colors.white70)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.orangeAccent.withOpacity(0.3))),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _recoveryWords.asMap().entries.map((e) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(6)),
              child: Text("${e.key + 1}. ${e.value}", style: const TextStyle(color: Colors.white, fontFamily: 'monospace')),
            )).toList(),
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: _nextStep,
            style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
            child: const Text("J'ai noté les mots", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Widget _buildConfirmationStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("3. Options et Confirmation", style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        if (_canCheckBiometrics)
          SwitchListTile(
            title: const Text("Utiliser la Biométrie", style: TextStyle(color: Colors.white)),
            subtitle: const Text("Empreinte ou FaceID en raccourci", style: TextStyle(color: Colors.white54)),
            value: _useBiometrics,
            activeColor: Colors.greenAccent,
            onChanged: (val) => setState(() => _useBiometrics = val),
          ),
        const SizedBox(height: 16),
        Container(
           padding: const EdgeInsets.all(12),
           decoration: BoxDecoration(color: Colors.red.withOpacity(0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.red.withOpacity(0.3))),
           child: const Text("Attention: Les notes actuellement dans ce dossier seront chiffrées indéchiffrables sans la clé.", style: TextStyle(color: Colors.redAccent, fontSize: 13)),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: _finalizeSetup,
            style: ElevatedButton.styleFrom(backgroundColor: Colors.greenAccent, foregroundColor: Colors.black),
            child: const Text("Verrouiller ce dossier", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }
}
