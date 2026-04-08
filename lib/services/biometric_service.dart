import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BiometricService {
  static const String _keyBiometricEnabled = 'is_biometric_enabled';
  final LocalAuthentication _localAuth = LocalAuthentication();

  // Singleton pattern
  static final BiometricService _instance = BiometricService._internal();
  factory BiometricService() => _instance;
  BiometricService._internal();

  /// Check if biometric authentication is enabled in preferences
  Future<bool> isBiometricEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyBiometricEnabled) ?? false;
  }

  /// Enable biometric authentication
  Future<void> enable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBiometricEnabled, true);
  }

  /// Disable biometric authentication
  Future<void> disable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBiometricEnabled, false);
  }

  /// Check if device supports biometric authentication
  Future<bool> canAuthenticate() async {
    try {
      final bool canCheckBiometrics = await _localAuth.canCheckBiometrics;
      final bool isDeviceSupported = await _localAuth.isDeviceSupported();
      return canCheckBiometrics || isDeviceSupported;
    } catch (e) {
      return false;
    }
  }

  /// True whenever any local_auth dialog is open anywhere in the app.
  /// When set, the lifecycle observer ignores ALL state changes (paused + resumed)
  /// so the app-level lock is never triggered during internal auth flows.
  static bool isInternalAuthProcess = false;

  /// True when the user is actively working inside an opened block or folder.
  /// Used to completely bypass AppLifecycle biometrics while they are navigating
  /// their own document, letting them use the camera, gallery, or just read.
  static bool isInsideSecureZone = false;

  /// Wraps any direct [local_auth] call so [isInternalAuthProcess] is always
  /// correctly set/cleared, even on exceptions.
  static Future<bool> runInternal(Future<bool> Function() fn) async {
    isInternalAuthProcess = true;
    try {
      return await fn();
    } finally {
      isInternalAuthProcess = false;
    }
  }

  /// Perform biometric authentication via BiometricService.
  Future<bool> authenticate({
    String reason = 'Accès à Pék',
    bool stickyAuth = true,
  }) {
    return runInternal(() => _localAuth.authenticate(
      localizedReason: reason,
      persistAcrossBackgrounding: stickyAuth,
      biometricOnly: false,
    ));
  }

  /// Test authentication and enable if successful
  /// Returns true if authentication succeeded and setting was saved
  Future<bool> testAndEnable() async {
    // First check if device supports biometrics
    final canAuth = await canAuthenticate();
    if (!canAuth) {
      return false;
    }

    // Test authentication
    final success = await authenticate(
      reason: 'Vérification pour activer le verrouillage',
      stickyAuth: false, // Don't persist for test
    );

    // Only save preference if authentication succeeded
    if (success) {
      await enable();
    }

    return success;
  }

  /// Get list of available biometric types
  Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      return await _localAuth.getAvailableBiometrics();
    } catch (e) {
      return [];
    }
  }
}
