import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';
import 'dart:math';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

class _EncryptArgs {
  final Uint8List plainBytes;
  final Uint8List keyBytes;
  const _EncryptArgs(this.plainBytes, this.keyBytes);
}

class _DecryptArgs {
  final Uint8List combined;
  final Uint8List keyBytes;
  const _DecryptArgs(this.combined, this.keyBytes);
}

// AES-256-CBC + PKCS7 padding (explicite)
Uint8List _aesEncryptCompute(_EncryptArgs args) {
  final rng = Random.secure();
  final ivBytes = List<int>.generate(16, (_) => rng.nextInt(256));
  final key = enc.Key(args.keyBytes);
  final iv = enc.IV(Uint8List.fromList(ivBytes));
  final cipher = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc, padding: 'PKCS7'));
  final encrypted = cipher.encryptBytes(args.plainBytes, iv: iv);
  final result = Uint8List(16 + encrypted.bytes.length);
  result.setRange(0, 16, ivBytes);
  result.setRange(16, result.length, encrypted.bytes);
  return result;
}

// Tente PKCS7 d'abord, puis NoPadding en fallback pour les anciens fichiers
Uint8List _aesDecryptCompute(_DecryptArgs args) {
  final iv = enc.IV(args.combined.sublist(0, 16));
  final encrypted = enc.Encrypted(args.combined.sublist(16));
  final key = enc.Key(args.keyBytes);

  // Tentative 1 : PKCS7 (format actuel)
  try {
    final cipher = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc, padding: 'PKCS7'));
    return Uint8List.fromList(cipher.decryptBytes(encrypted, iv: iv));
  } catch (e) {
    final msg = e.toString();
    // Si le padding est invalide, essayer sans padding (anciens fichiers corrompus)
    if (msg.contains('pad block') || msg.contains('padding') || msg.contains('Invalid argument')) {
      debugPrint('WARN: [EncryptionService] PKCS7 echoue ($msg) — fallback NoPadding');
      try {
        final cipherNoPad = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc, padding: null));
        return Uint8List.fromList(cipherNoPad.decryptBytes(encrypted, iv: iv));
      } catch (e2) {
        debugPrint('ERROR: [EncryptionService] NoPadding aussi echoue: $e2');
        rethrow;
      }
    }
    rethrow;
  }
}

class EncryptionService {
  static Future<String> encryptFileWithKey(
    String filePath,
    Uint8List masterKey,
  ) async {
    if (masterKey.length != 32) {
      throw Exception('[EncryptionService] Cle invalide: ${masterKey.length} octets (attendu 32)');
    }
    final sourceFile = File(filePath);
    if (!await sourceFile.exists()) {
      throw Exception('[EncryptionService] Fichier source introuvable: $filePath');
    }
    final cleanPath = filePath.endsWith('.enc') ? filePath.substring(0, filePath.length - 4) : filePath;
    final dotIdx = cleanPath.lastIndexOf('.');
    final ext = dotIdx != -1 ? cleanPath.substring(dotIdx) : '';
    final appDir = await getApplicationDocumentsDirectory();
    final mediaDir = Directory('${appDir.path}/media');
    if (!await mediaDir.exists()) await mediaDir.create(recursive: true);
    final uuid = const Uuid().v4();
    final destPath = '${mediaDir.path}/$uuid$ext';
    await sourceFile.copy(destPath);
    debugPrint('DEBUG: [EncryptionService] Copie vers: $destPath');
    try {
      final plainBytes = await File(destPath).readAsBytes();
      final combined = await compute(_aesEncryptCompute, _EncryptArgs(plainBytes, masterKey));
      final encPath = '$destPath.enc';

      // Flush de securite : garantit que les octets sont physiquement ecrits sur le disque
      final raf = await File(encPath).open(mode: FileMode.writeOnly);
      await raf.writeFrom(combined);
      await raf.flush();
      await raf.close();

      await File(destPath).delete();
      if (!await File(encPath).exists()) {
        throw Exception('[EncryptionService] Fichier .enc non cree: $encPath');
      }
      debugPrint('DEBUG: [EncryptionService] Chiffre -> $encPath (${combined.length} octets)');
      return encPath;
    } catch (e) {
      try { await File(destPath).delete(); } catch (_) {}
      rethrow;
    }
  }

  static Future<String> encryptFile(String filePath, String encryptionKey) =>
      encryptFileWithKey(filePath, _deriveKeyFromString(encryptionKey));

  static Future<Uint8List> decryptFileToMemoryWithKey(
    String encryptedFilePath,
    Uint8List masterKey,
  ) async {
    final file = File(encryptedFilePath);
    if (!await file.exists()) {
      throw Exception('[EncryptionService] Fichier chiffre introuvable: $encryptedFilePath');
    }
    final encBytes = await file.readAsBytes();
    return compute(_aesDecryptCompute, _DecryptArgs(encBytes, masterKey));
  }

  static Future<Uint8List> decryptFileToMemory(String encryptedFilePath, String encryptionKey) =>
      decryptFileToMemoryWithKey(encryptedFilePath, _deriveKeyFromString(encryptionKey));

  static Uint8List deriveKeyBytesFromString(String keyString) => _deriveKeyFromString(keyString);

  static Uint8List _deriveKeyFromString(String keyString) {
    final digest = sha256.convert(utf8.encode(keyString));
    return Uint8List.fromList(digest.bytes);
  }

  static bool isEncrypted(String filePath) => filePath.endsWith('.enc');

  static String getOriginalPath(String encryptedPath) =>
      encryptedPath.endsWith('.enc') ? encryptedPath.substring(0, encryptedPath.length - 4) : encryptedPath;
}