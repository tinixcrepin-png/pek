import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'encryption_service.dart';

/// Service for streaming encrypted audio files
/// Decrypts audio in memory and plays via just_audio
class AudioStreamService {
  static final AudioStreamService _instance = AudioStreamService._internal();
  static final Map<String, String> _decryptedAudioCache = {};

  factory AudioStreamService() {
    return _instance;
  }

  AudioStreamService._internal();

  /// Create an audio player for an encrypted file
  /// Decrypts to a temporary file and plays it
  static Future<AudioPlayer> createEncryptedAudioPlayer(
    String encryptedFilePath,
    String encryptionKey,
  ) async {
    final keyBytes = EncryptionService.deriveKeyBytesFromString(encryptionKey);
    return createEncryptedAudioPlayerWithKey(encryptedFilePath, keyBytes);
  }

  /// Create an audio player for an encrypted file using a raw MasterKey (Uint8List)
  static Future<AudioPlayer> createEncryptedAudioPlayerWithKey(
    String encryptedFilePath,
    Uint8List masterKey,
  ) async {
    final player = AudioPlayer();

    try {
      print('DEBUG: [AudioPlayer] Creating encrypted audio player');

      // Check cache first
      if (_decryptedAudioCache.containsKey(encryptedFilePath)) {
        print('DEBUG: [AudioPlayer] Using cached decrypted file');
        final cachedPath = _decryptedAudioCache[encryptedFilePath]!;
        await player.setFilePath(cachedPath);
        return player;
      }

      // Decrypt to memory
      print('DEBUG: [AudioPlayer] Decrypting audio file to memory');
      final decryptedBytes = await EncryptionService.decryptFileToMemoryWithKey(
        encryptedFilePath,
        masterKey,
      );

      print('DEBUG: [AudioPlayer] Decrypted ${decryptedBytes.length} bytes');

      // Save to temporary file — preserve original extension
      final tempDir = await getTemporaryDirectory();
      final cleanPath = encryptedFilePath.endsWith('.enc')
          ? encryptedFilePath.substring(0, encryptedFilePath.length - 4)
          : encryptedFilePath;
      final dotIdx = cleanPath.lastIndexOf('.');
      final ext = dotIdx != -1 ? cleanPath.substring(dotIdx) : '.mp3';
      final tempFile = File('${tempDir.path}/audio_${DateTime.now().millisecondsSinceEpoch}$ext');
      await tempFile.writeAsBytes(decryptedBytes);

      print('DEBUG: [AudioPlayer] Saved decrypted audio to ${tempFile.path}');

      // Cache the path
      _decryptedAudioCache[encryptedFilePath] = tempFile.path;

      await player.setFilePath(tempFile.path);
      return player;
    } catch (e) {
      player.dispose();
      throw Exception('Failed to create encrypted audio player: $e');
    }
  }

  /// Create an audio player for a regular (unencrypted) file
  static Future<AudioPlayer> createAudioPlayer(String filePath) async {
    final player = AudioPlayer();
    
    try {
      await player.setFilePath(filePath);
      return player;
    } catch (e) {
      player.dispose();
      throw Exception('Failed to create audio player: $e');
    }
  }

  /// Clear the decrypted audio cache
  static Future<void> clearCache() async {
    for (final path in _decryptedAudioCache.values) {
      try {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (e) {
        print('WARNING: Failed to delete cached audio file: $e');
      }
    }
    _decryptedAudioCache.clear();
  }
}
