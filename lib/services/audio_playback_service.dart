import 'package:flutter/material.dart';
import 'dart:typed_data';
import 'package:just_audio/just_audio.dart';
import 'audio_stream_service.dart';

/// Service to maintain a single global AudioPlayer instance.
/// Prevents multiple audios from playing simultaneously and allows 
/// seamless transition between compact list view and full-screen player.
class AudioPlaybackService extends ChangeNotifier {
  static final AudioPlaybackService _instance = AudioPlaybackService._internal();

  factory AudioPlaybackService() {
    return _instance;
  }

  AudioPlaybackService._internal();

  AudioPlayer? _currentPlayer;
  String? _currentFilePath;
  bool _isPlaying = false;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;

  AudioPlayer? get currentPlayer => _currentPlayer;
  String? get currentFilePath => _currentFilePath;
  bool get isPlaying => _isPlaying;
  Duration get duration => _duration;
  Duration get position => _position;

  /// Starts or resumes playback for a specific file.
  /// Accepte soit une String encryptionKey (ancienne archi) soit une Uint8List masterKey (nouvelle archi).
  Future<AudioPlayer> playAudio(
    String filePath, {
    bool isEncrypted = false,
    String? encryptionKey,
    Uint8List? masterKey,
  }) async {
    // Si le même fichier est déjà chargé, juste reprendre
    if (_currentFilePath == filePath && _currentPlayer != null) {
      if (!_isPlaying) {
        await _currentPlayer!.play();
      }
      return _currentPlayer!;
    }

    await stopAndDispose();
    _currentFilePath = filePath;

    try {
      if (isEncrypted) {
        if (masterKey != null) {
          // Nouvelle architecture : MasterKey Uint8List
          _currentPlayer = await AudioStreamService.createEncryptedAudioPlayerWithKey(filePath, masterKey);
        } else if (encryptionKey != null) {
          // Ancienne architecture : String key (backward compat)
          _currentPlayer = await AudioStreamService.createEncryptedAudioPlayer(filePath, encryptionKey);
        } else {
          throw Exception('Audio chiffré mais aucune clé fournie (masterKey ou encryptionKey)');
        }
      } else {
        _currentPlayer = AudioPlayer();
        await _currentPlayer!.setFilePath(filePath);
      }

      _setupListeners();
      await _currentPlayer!.play();
      return _currentPlayer!;
    } catch (e) {
      _currentFilePath = null;
      _currentPlayer = null;
      notifyListeners();
      rethrow;
    }
  }
  
  /// Pauses currently playing audio.
  Future<void> pauseAudio() async {
    if (_currentPlayer != null && _isPlaying) {
      await _currentPlayer!.pause();
    }
  }

  Future<void> seek(Duration position) async {
    if (_currentPlayer != null) {
      await _currentPlayer!.seek(position);
    }
  }

  /// Stop entirely and release resources
  Future<void> stopAndDispose() async {
    if (_currentPlayer != null) {
      await _currentPlayer!.stop();
      await _currentPlayer!.dispose();
      _currentPlayer = null;
    }
    _currentFilePath = null;
    _isPlaying = false;
    _duration = Duration.zero;
    _position = Duration.zero;
    notifyListeners();
  }

  void _setupListeners() {
    if (_currentPlayer == null) return;

    _currentPlayer!.playingStream.listen((playing) {
      _isPlaying = playing;
      notifyListeners();
    });

    _currentPlayer!.positionStream.listen((pos) {
      _position = pos;
      notifyListeners();
    });

    _currentPlayer!.durationStream.listen((dur) {
      _duration = dur ?? Duration.zero;
      notifyListeners();
    });
    
    _currentPlayer!.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
         _isPlaying = false;
         _position = Duration.zero;
         _currentPlayer?.seek(Duration.zero);
         _currentPlayer?.pause();
         notifyListeners();
      }
    });
  }
}
