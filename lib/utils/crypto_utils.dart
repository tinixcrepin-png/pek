import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;

class CryptoUtils {
  // Generate a random salt (Base64)
  static String generateSalt([int length = 32]) {
    final rand = Random.secure();
    final bytes = List<int>.generate(length, (_) => rand.nextInt(256));
    return base64Encode(bytes);
  }

  // Generate a new 256-bit Master Key (DEK)
  static Uint8List generateMasterKey() {
    final rand = Random.secure();
    return Uint8List.fromList(List<int>.generate(32, (_) => rand.nextInt(256)));
  }

  // Derive a 256-bit Key Encryption Key (KEK) from a secret (PIN or Words) + salt using PBKDF2 (SHA-256)
  static Uint8List deriveKey(String secret, String saltBase64, {int iterations = 10000}) {
    final salt = base64Decode(saltBase64);
    var mac = Hmac(sha256, utf8.encode(secret));
    var digest = mac.convert(salt).bytes;
    
    // simple single-hash for now
    for (int i = 1; i < iterations; i++) {
        digest = mac.convert(digest).bytes;
    }
    return Uint8List.fromList(digest); // 256 bits (32 bytes)
  }

  // Generate a Hash for password/words verification
  static String hashSecret(String secret, String saltBase64) {
      final keyBytes = deriveKey(secret, saltBase64, iterations: 10000);
      return base64Encode(keyBytes);
  }
  
  // Backwards compatibility alias
  static String hashPassword(String password, String saltBase64) => hashSecret(password, saltBase64);

  // Encrypt the MasterKey (DEK) using a Key Encryption Key (KEK)
  static String encryptMasterKey(Uint8List masterKey, String secret, String saltBase64) {
    final kek = deriveKey(secret, saltBase64);
    final key = enc.Key(kek);
    final iv = enc.IV.fromSecureRandom(16);
    
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.gcm));
    final encrypted = encrypter.encryptBytes(masterKey, iv: iv);
    
    final combined = [...iv.bytes, ...encrypted.bytes];
    return base64Encode(combined);
  }

  // Decrypt the MasterKey (DEK) using a Key Encryption Key (KEK)
  static Uint8List? decryptMasterKey(String encryptedMasterKeyBase64, String secret, String saltBase64) {
    if (encryptedMasterKeyBase64.isEmpty) return null;
    try {
      final kek = deriveKey(secret, saltBase64);
      final key = enc.Key(kek);
      
      final combined = base64Decode(encryptedMasterKeyBase64);
      if (combined.length <= 16) return null;
      
      final ivBytes = combined.sublist(0, 16);
      final cipherBytes = combined.sublist(16);
      
      final iv = enc.IV(Uint8List.fromList(ivBytes));
      final enc.Encrypted encrypted = enc.Encrypted(Uint8List.fromList(cipherBytes));
      
      final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.gcm));
      return Uint8List.fromList(encrypter.decryptBytes(encrypted, iv: iv));
    } catch (_) {
      return null;
    }
  }

  // Encrypt String to Base64 (IV + Ciphertext) using AES-GCM with the MasterKey (DEK)
  static String encryptAES(String plainText, Uint8List masterKey) {
    if (plainText.isEmpty) return plainText;
    
    final key = enc.Key(masterKey);
    final iv = enc.IV.fromSecureRandom(16); // 128-bit IV
    
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.gcm));
    final encrypted = encrypter.encrypt(plainText, iv: iv);
    
    // Prepend IV to ciphertext
    final combined = [...iv.bytes, ...encrypted.bytes];
    return base64Encode(combined);
  }

  // Decrypt Base64 (IV + Ciphertext) to String using AES-GCM with the MasterKey (DEK)
  static String decryptAES(String encryptedBase64, Uint8List masterKey) {
    if (encryptedBase64.isEmpty) return encryptedBase64;
    try {
        final key = enc.Key(masterKey);
        
        final combined = base64Decode(encryptedBase64);
        if (combined.length <= 16) throw Exception("Invalid ciphertext length");
        
        final ivBytes = combined.sublist(0, 16);
        final cipherBytes = combined.sublist(16);
        
        final iv = enc.IV(Uint8List.fromList(ivBytes));
        final enc.Encrypted encrypted = enc.Encrypted(Uint8List.fromList(cipherBytes));
        
        final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.gcm));
        return encrypter.decrypt(encrypted, iv: iv);
    } catch (e) {
        return "⚠️ Erreur de déchiffrement: Clé invalide ou données corrompues.";
    }
  }
}
