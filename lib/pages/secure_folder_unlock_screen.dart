import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:local_auth/local_auth.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/block_service.dart';
import '../services/biometric_service.dart';
import '../models/idea_folder_model.dart';
import '../utils/crypto_utils.dart';
import 'folder_detail_screen.dart';

/// Stage of the cascade unlock flow
enum UnlockStage { biometric, pin, wordsRecovery }

class SecureFolderUnlockScreen extends StatefulWidget {
  final IdeaFolder folder;

  const SecureFolderUnlockScreen({Key? key, required this.folder}) : super(key: key);

  @override
  _SecureFolderUnlockScreenState createState() => _SecureFolderUnlockScreenState();
}

class _SecureFolderUnlockScreenState extends State<SecureFolderUnlockScreen> {
  final TextEditingController _passController = TextEditingController();
  final TextEditingController _wordsController = TextEditingController();
  final LocalAuthentication _auth = LocalAuthentication();

  UnlockStage _stage = UnlockStage.biometric;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _onScreenOpen());
  }

  void _onScreenOpen() {
    final blockService = context.read<BlockService>();
    final folder = blockService.foldersBox.get(widget.folder.id) ?? widget.folder;

    // If biometrics disabled → go directly to PIN
    if (!folder.isBiometricEnabled) {
      setState(() => _stage = UnlockStage.pin);
      return;
    }

    // If J+1 pending: biometrics blocked, go directly to PIN with warning
    if (blockService.requireManualValidation(folder.id)) {
      setState(() => _stage = UnlockStage.pin);
      return;
    }

    // Otherwise auto-trigger biometrics
    _triggerBiometric();
  }

  Future<void> _triggerBiometric() async {
    try {
      final bool canAuth = await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
      if (!canAuth || !mounted) return;

      final bool didAuth = await BiometricService.runInternal(() => _auth.authenticate(
        localizedReason: "Vérifiez votre identité pour accéder au coffre",
        persistAcrossBackgrounding: true,
        biometricOnly: false,
      ));

      if (!mounted) return;

      if (didAuth) {
        final blockService = context.read<BlockService>();
        // Grace period: biometric alone = access (DEK decrypted via grace key)
        if (blockService.isInGracePeriod(widget.folder.id)) {
          final success = blockService.unlockFolderByGrace(widget.folder.id);
          if (success) {
            _navigateToFolder(showGraceDialog: true);
            return;
          }
        }
        // Normal / J+1: bio passed, now show PIN field
        setState(() => _stage = UnlockStage.pin);
      } else {
        // Biometric failed or was cancelled — if validated, keep folder closed entirely
        final folder = context.read<BlockService>().foldersBox.get(widget.folder.id);
        if (folder?.isValidated == true) {
          if (mounted) Navigator.of(context).pop(); // Stay locked
        } else {
          setState(() => _stage = UnlockStage.pin); // Pre-validation: allow PIN fallback
        }
      }
    } catch (e) {
      debugPrint("Biometric error: $e");
      // On error during pre-validation, fall back to PIN; post-validation, stay closed
      final folder = context.read<BlockService>().foldersBox.get(widget.folder.id);
      if (folder?.isValidated == true) {
        if (mounted) Navigator.of(context).pop();
      } else {
        if (mounted) setState(() => _stage = UnlockStage.pin);
      }
    }
  }

  void _unlockWithPin() {
    final pin = _passController.text;
    final blockService = context.read<BlockService>();

    setState(() => _isLoading = true);
    Future.delayed(const Duration(milliseconds: 80), () {
      if (!mounted) return;

      final requiresValidation = blockService.requireManualValidation(widget.folder.id);

      bool success;
      if (requiresValidation) {
        // J+1 phase: use validateAndSeal to mark isValidated=true + clear grace key
        success = blockService.validateAndSeal(widget.folder.id, pin);
        if (!success) {
          setState(() => _isLoading = false);
          _showValidationFailDialog();
          return;
        }
      } else {
        success = blockService.unlockFolder(widget.folder.id, pin);
        if (success) {
          // If in grace period but user chose to enter PIN, auto-migrate
          _migrateIfNeeded(pin, blockService);
        }
      }

      setState(() => _isLoading = false);
      if (success) {
        _navigateToFolder();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Mot de passe incorrect")),
        );
      }
    });
  }

  Future<void> _migrateIfNeeded(String password, BlockService blockService) async {
    final folder = blockService.foldersBox.get(widget.folder.id);
    if (folder == null || folder.encryptedMasterKeyByPin != null) return;
    if (folder.cryptoSalt == null) return;
    final oldKey = CryptoUtils.deriveKey(password, folder.cryptoSalt!);
    final encByPin = CryptoUtils.encryptMasterKey(oldKey, password, folder.cryptoSalt!);
    await blockService.foldersBox.put(folder.id, folder.copyWith(encryptedMasterKeyByPin: encByPin));
    blockService.unlockFolder(folder.id, password);
  }

  /// Failed J+1 validation: identity proven via biometrics, allow PIN reset
  void _showValidationFailDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(LucideIcons.shieldQuestion, color: Colors.orangeAccent),
          SizedBox(width: 10),
          Expanded(child: Text("Code incorrect", style: TextStyle(color: Colors.orangeAccent, fontSize: 17))),
        ]),
        content: const Text(
          "Votre identité a été prouvée par biométrie. Votre secret n'était pas encore homologué — vous pouvez le réinitialiser maintenant.",
          style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Réessayer", style: TextStyle(color: Colors.white38)),
          ),
          ElevatedButton.icon(
            icon: const Icon(LucideIcons.refreshCw, size: 16),
            label: const Text("Redéfinir mon code"),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orangeAccent, foregroundColor: Colors.black),
            onPressed: () {
              Navigator.pop(ctx);
              _showResetPinAfterBioDialog();
            },
          ),
        ],
      ),
    );
  }

  void _showResetPinAfterBioDialog() {
    final c1 = TextEditingController();
    final c2 = TextEditingController();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text("Définir un nouveau code", style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _pinField(c1, "Nouveau code PIN"),
            const SizedBox(height: 10),
            _pinField(c2, "Confirmer le code"),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Annuler", style: TextStyle(color: Colors.white38))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orangeAccent, foregroundColor: Colors.black),
            onPressed: () async {
              if (c1.text.length < 4 || c1.text != c2.text) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Codes invalides ou différents")));
                return;
              }
              final blockService = context.read<BlockService>();
              // We need the master key — unlock via grace key first (bio was just done)
              final graceSuccess = blockService.unlockFolderByGrace(widget.folder.id);
              final masterKey = graceSuccess ? blockService.getUnlockedMasterKey(widget.folder.id) : null;
              final folder = blockService.foldersBox.get(widget.folder.id);

              if (folder != null && folder.cryptoSalt != null && masterKey != null) {
                final newHash = CryptoUtils.hashSecret(c1.text, folder.cryptoSalt!);
                final newEncPin = CryptoUtils.encryptMasterKey(masterKey, c1.text, folder.cryptoSalt!);
                await blockService.foldersBox.put(folder.id, folder.copyWith(
                  passwordHash: newHash,
                  encryptedMasterKeyByPin: newEncPin,
                  isValidated: true,
                  clearGraceKey: true,
                ));
              }
              if (!mounted) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("✅ Nouveau code défini. Coffre validé.")));
              _navigateToFolder();
            },
            child: const Text("Confirmer"),
          ),
        ],
      ),
    );
  }

  /// PRE-VALIDATION: biometric proves identity → allow setting a new PIN without 12 words
  /// Only callable when isValidated == false (secret not yet certified/homologated)
  Future<void> _biometricResetPreValidation() async {
    try {
      final bool canAuth = await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
      if (!canAuth) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Biométrie non disponible.")));
        return;
      }
      final bool didAuth = await BiometricService.runInternal(() => _auth.authenticate(
        localizedReason: "Prouvez votre identité pour définir un nouveau code",
        persistAcrossBackgrounding: true,
        biometricOnly: false,
      ));
      if (!didAuth || !mounted) return;

      // Biometric passed → unlock via grace key (DEK accessible)
      final blockService = context.read<BlockService>();
      final graceSuccess = blockService.unlockFolderByGrace(widget.folder.id);
      final masterKey = graceSuccess ? blockService.getUnlockedMasterKey(widget.folder.id) : null;

      if (masterKey == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Impossible de récupérer la clé — dossier non migré.")));
        return;
      }

      // Show new PIN dialog
      _showResetPinAfterBioDialog();
    } catch (e) {
      debugPrint("Biometric reset error: $e");
    }
  }

  Widget _pinField(TextEditingController ctrl, String hint) => TextField(
    controller: ctrl,
    obscureText: true,
    style: const TextStyle(color: Colors.white),
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.white38),
      filled: true, fillColor: Colors.white10,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
    ),
  );

  void _unlockWithWords() {
    final words = _wordsController.text.trim();
    final blockService = context.read<BlockService>();
    final folder = blockService.foldersBox.get(widget.folder.id) ?? widget.folder;
    if (folder.cryptoSalt == null) return;

    setState(() => _isLoading = true);
    Future.delayed(const Duration(milliseconds: 80), () {
      if (!mounted) return;
      final success = blockService.unlockFolderWithWords(folder.id, words);
      setState(() => _isLoading = false);
      if (success) {
        _showMasterResetDialog();
      } else {
        // Fallback hash check for old-format folders
        if (folder.recoveryHash != null) {
          final hash = CryptoUtils.hashSecret(words, folder.cryptoSalt!);
          if (hash == folder.recoveryHash) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text("Mots corrects. Déverrouillez via PIN d'abord pour migrer ce coffre.")));
            setState(() => _stage = UnlockStage.pin);
            return;
          }
        }
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Mots de récupération invalides")));
      }
    });
  }

  void _showMasterResetDialog() {
    final c1 = TextEditingController();
    final c2 = TextEditingController();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.shield_outlined, color: Colors.greenAccent, size: 22),
            SizedBox(width: 8),
            Text("Accès Maître Accordé", style: TextStyle(color: Colors.greenAccent, fontSize: 16, fontWeight: FontWeight.bold)),
          ]),
          const SizedBox(height: 6),
          const Text("Vous pouvez définir un nouveau code PIN maintenant ou entrer sans modifier.", style: TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.normal)),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          _pinField(c1, "Nouveau code PIN"),
          const SizedBox(height: 10),
          _pinField(c2, "Confirmer"),
        ]),
        actions: [
          TextButton(
            onPressed: () { Navigator.pop(ctx); _navigateToFolder(); },
            child: const Text("Entrer sans modifier", style: TextStyle(color: Colors.white38)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.greenAccent, foregroundColor: Colors.black),
            onPressed: () async {
              if (c1.text.length < 4 || c1.text != c2.text) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Codes invalides")));
                return;
              }
              final blockService = context.read<BlockService>();
              final folder = blockService.foldersBox.get(widget.folder.id);
              final masterKey = blockService.getUnlockedMasterKey(widget.folder.id);
              if (folder != null && folder.cryptoSalt != null && masterKey != null) {
                final newHash = CryptoUtils.hashSecret(c1.text, folder.cryptoSalt!);
                final newEncPin = CryptoUtils.encryptMasterKey(masterKey, c1.text, folder.cryptoSalt!);
                await blockService.foldersBox.put(folder.id, folder.copyWith(
                  passwordHash: newHash, encryptedMasterKeyByPin: newEncPin,
                ));
              }
              if (!mounted) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("✅ Nouveau code défini.")));
              _navigateToFolder();
            },
            child: const Text("Définir ce code"),
          ),
        ],
      ),
    );
  }

  void _navigateToFolder({bool showGraceDialog = false}) {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (navCtx) => FolderDetailScreen(
          folder: widget.folder,
          parentBlockId: widget.folder.parentFolderId ?? 'root',
          showGraceDialog: showGraceDialog,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final blockService = context.watch<BlockService>();
    final folder = blockService.foldersBox.get(widget.folder.id) ?? widget.folder;
    final requiresValidation = blockService.requireManualValidation(folder.id);
    final isGrace = blockService.isInGracePeriod(folder.id);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                requiresValidation ? LucideIcons.shieldAlert
                    : isGrace ? LucideIcons.shieldCheck
                    : LucideIcons.lock,
                size: 72,
                color: requiresValidation ? Colors.orangeAccent
                    : isGrace ? Colors.greenAccent
                    : Colors.white,
              ),
              const SizedBox(height: 20),
              Text(
                widget.folder.name,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
              ),
              const SizedBox(height: 6),
              const Text("Dossier Sécurisé (AES-256)", textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white38, fontSize: 13)),
              const SizedBox(height: 28),

              // ── Contextual Banner ──────────────────────────────────────
              if (isGrace)
                _banner(Colors.green, LucideIcons.info,
                  "Le dossier n'est pas encore complètement sécurisé. La validation finale de votre mot de passe aura lieu dans 24h. Vous pouvez valider immédiatement dans les Paramètres du dossier."),
              if (requiresValidation)
                _banner(Colors.orange, LucideIcons.alertTriangle,
                  "Vérification de sécurité (Jour 1) : Pour garantir que vous n'oublierez pas votre secret, la biométrie est suspendue. Veuillez saisir manuellement votre code pour valider définitivement le coffre."),

              const SizedBox(height: 8),

              // ── STAGE: Biometric ───────────────────────────────────────
              if (_stage == UnlockStage.biometric) ...[
                const Text("Étape 1 / 2 — Vérification biométrique", textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white54, fontSize: 13)),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  icon: const Icon(LucideIcons.fingerprint),
                  label: const Text("Scanner l'empreinte", style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  onPressed: _triggerBiometric,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 20),
                // POST-VALIDATION: No PIN bypass allowed — biometric is mandatory gate
                if (!folder.isValidated)
                  TextButton(
                    onPressed: () => setState(() => _stage = UnlockStage.pin),
                    child: const Text("Entrer le code directement", style: TextStyle(color: Colors.white38)),
                  ),
                TextButton(
                  onPressed: () => setState(() => _stage = UnlockStage.wordsRecovery),
                  child: const Text("Utiliser les 12 mots de secours", style: TextStyle(color: Colors.white24)),
                ),
              ],

              // ── STAGE: PIN ─────────────────────────────────────────────
              if (_stage == UnlockStage.pin) ...[
                if (!requiresValidation)
                  const Text("Clé de l'alphabet secret", textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white54, fontSize: 13))
                else
                  const Text("Saisie obligatoire du code (J+1)", textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.orangeAccent, fontSize: 13)),
                const SizedBox(height: 16),
                TextField(
                  controller: _passController,
                  obscureText: true,
                  autofocus: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: "Mot de passe / PIN",
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true, fillColor: Colors.white10,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                  onSubmitted: (_) => _unlockWithPin(),
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: _isLoading ? null : _unlockWithPin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: requiresValidation ? Colors.orangeAccent : Colors.white,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                      : Text(requiresValidation ? "Valider & Sceller" : "Déverrouiller",
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 20),
                // POST-VALIDATION: No biometric bypass from PIN stage — stay locked if user abandons
                if (folder.isBiometricEnabled && !requiresValidation && !folder.isValidated)
                  TextButton.icon(
                    icon: const Icon(LucideIcons.fingerprint, size: 16, color: Colors.white38),
                    label: const Text("Retour à la biométrie", style: TextStyle(color: Colors.white38)),
                    onPressed: () => setState(() => _stage = UnlockStage.biometric),
                  ),
                TextButton(
                  onPressed: () => setState(() => _stage = UnlockStage.wordsRecovery),
                  child: const Text("Mot de passe oublié ? Utiliser les 12 mots", style: TextStyle(color: Colors.white24)),
                ),
              ],

              // ── STAGE: 12 Words / Recovery ─────────────────────────────
              if (_stage == UnlockStage.wordsRecovery) ...[
                if (!folder.isValidated) ...[
                  // PRE-VALIDATION (J-0): Identity not yet certified → bio gate first
                  _banner(Colors.blue, LucideIcons.info,
                    "Votre secret n'a pas encore été homologué. Votre identité (biométrie) suffit pour définir un nouveau code."),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    icon: const Icon(LucideIcons.fingerprint),
                    label: const Text("Scanner l'empreinte pour réinitialiser", style: TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: _isLoading ? null : _biometricResetPreValidation,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blueAccent, foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Divider(color: Colors.white12),
                  const Text("— ou si vous avez la phrase —", textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white24, fontSize: 11)),
                  const SizedBox(height: 12),
                ] else ...[
                  // POST-VALIDATION: 12 words are the ONLY recovery path
                  _banner(Colors.orange, LucideIcons.shieldAlert,
                    "Le coffre est scellé. Seule la phrase de 12 mots permet de réinitialiser votre code."),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _wordsController,
                  maxLines: 4,
                  style: const TextStyle(color: Colors.white, fontFamily: 'monospace'),
                  decoration: InputDecoration(
                    hintText: "mot1 mot2 mot3 ... mot12",
                    hintStyle: const TextStyle(color: Colors.white24),
                    filled: true, fillColor: Colors.white10,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: _isLoading ? null : _unlockWithWords,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orangeAccent, foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                      : const Text("Restaurer l'accès", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 20),
                TextButton(
                  onPressed: () => setState(() => _stage = folder.isBiometricEnabled
                      ? UnlockStage.biometric : UnlockStage.pin),
                  child: const Text("← Retour", style: TextStyle(color: Colors.white38)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _banner(Color color, IconData icon, String text) => Container(
    padding: const EdgeInsets.all(14),
    margin: const EdgeInsets.only(bottom: 16),
    decoration: BoxDecoration(
      color: color.withOpacity(0.08),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color.withOpacity(0.4)),
    ),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, color: color, size: 18)),
      const SizedBox(width: 10),
      Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 12.5, height: 1.4))),
    ]),
  );
}
