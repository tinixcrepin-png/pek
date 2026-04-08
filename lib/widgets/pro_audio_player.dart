import 'package:flutter/material.dart';
import 'dart:typed_data';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/audio_playback_service.dart';
import '../services/encryption_service.dart';

/// Professional full-screen audio player
class ProAudioPlayer extends StatefulWidget {
  final String filePath;
  final String? encryptionKey;   // ancienne archi (backward compat)
  final Uint8List? masterKey;    // nouvelle archi (prioritaire)
  final bool isEncrypted;
  final VoidCallback? onClose;

  const ProAudioPlayer({
    super.key,
    required this.filePath,
    this.encryptionKey,
    this.masterKey,
    this.isEncrypted = false,
    this.onClose,
  });

  @override
  State<ProAudioPlayer> createState() => _ProAudioPlayerState();
}

class _ProAudioPlayerState extends State<ProAudioPlayer> {
  final AudioPlaybackService _audioService = AudioPlaybackService();
  bool _isPlaying = false;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _audioService.addListener(_onAudioServiceUpdated);
    _initializeAudio();
  }

  void _onAudioServiceUpdated() {
    if (!mounted) return;
    if (_audioService.currentFilePath == widget.filePath) {
      setState(() {
        _isPlaying = _audioService.isPlaying;
        _duration = _audioService.duration;
        _position = _audioService.position;
      });
    } else if (_isPlaying) {
      setState(() {
        _isPlaying = false;
        _position = Duration.zero;
      });
    }
  }

  // Fire-and-forget: ne bloque jamais l'UI
  void _initializeAudio() {
    if (_audioService.currentFilePath == widget.filePath) {
      // Déjà chargé — synchroniser l'état immédiatement
      setState(() {
        _isPlaying = _audioService.isPlaying;
        _duration = _audioService.duration;
        _position = _audioService.position;
      });
      if (!_isPlaying) {
        _audioService.playAudio(
          widget.filePath,
          isEncrypted: widget.isEncrypted,
          encryptionKey: widget.encryptionKey,
        ).catchError((e) {
          if (mounted) setState(() => _errorMessage = 'Erreur: $e');
        });
      }
      return;
    }

    // Lancer la lecture en arrière-plan — l'UI s'affiche immédiatement
    _audioService.playAudio(
      widget.filePath,
      isEncrypted: widget.isEncrypted,
      encryptionKey: widget.encryptionKey,
      masterKey: widget.masterKey,
    ).catchError((e) {
      if (mounted) setState(() => _errorMessage = 'Erreur: $e');
    });
  }

  Future<void> _togglePlayPause() async {
    try {
      if (_isPlaying) {
        await _audioService.pauseAudio();
      } else {
        await _audioService.playAudio(
          widget.filePath,
          isEncrypted: widget.isEncrypted,
          encryptionKey: widget.encryptionKey,
          masterKey: widget.masterKey,
        );
      }
    } catch (e) {
      if (mounted) setState(() => _errorMessage = 'Erreur de lecture');
    }
  }

  Future<void> _skipForward() async {
    if (_audioService.currentFilePath == widget.filePath) {
      await _audioService.seek(_position + const Duration(seconds: 5));
    }
  }

  Future<void> _skipBackward() async {
    if (_audioService.currentFilePath == widget.filePath) {
      final newPos = _position - const Duration(seconds: 5);
      await _audioService.seek(newPos.isNegative ? Duration.zero : newPos);
    }
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _audioService.removeListener(_onAudioServiceUpdated);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _errorMessage != null ? _buildErrorBody() : _buildPlayerBody(),
    );
  }

  Widget _buildErrorBody() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 48),
          const SizedBox(height: 16),
          Text(
            _errorMessage!,
            style: const TextStyle(color: Colors.red, fontSize: 16),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerBody() {
    final bool isLoading = _duration == Duration.zero && !_isPlaying && _errorMessage == null;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Album art
        Container(
          width: MediaQuery.of(context).size.width * 0.8,
          height: MediaQuery.of(context).size.width * 0.8,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: Colors.purple.withOpacity(0.15),
            border: Border.all(color: Colors.purple.withOpacity(0.4), width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.purple.withOpacity(0.1),
                blurRadius: 30,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Center(
            child: isLoading
                ? const CircularProgressIndicator(color: Colors.purple)
                : const Icon(LucideIcons.music, color: Colors.purple, size: 80),
          ),
        ),
        const SizedBox(height: 48),

        // Progress bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            children: [
              SliderTheme(
                data: SliderThemeData(
                  trackHeight: 6,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                ),
                child: Slider(
                  value: _duration.inMilliseconds > 0
                      ? (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0)
                      : 0.0,
                  onChanged: isLoading
                      ? null
                      : (value) {
                          final newPos = Duration(
                            milliseconds: (value * _duration.inMilliseconds).toInt(),
                          );
                          if (_audioService.currentFilePath == widget.filePath) {
                            _audioService.seek(newPos);
                          }
                        },
                  activeColor: Colors.purple,
                  inactiveColor: Colors.purple.withOpacity(0.2),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_formatDuration(_position),
                      style: const TextStyle(color: Colors.white, fontSize: 14)),
                  Text(_formatDuration(_duration),
                      style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 14)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 48),

        // Controls
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(LucideIcons.rewind, color: Colors.white, size: 32),
                  onPressed: isLoading ? null : _skipBackward,
                ),
                const Text('-5s', style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(width: 32),
            GestureDetector(
              onTap: isLoading ? null : _togglePlayPause,
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isLoading ? Colors.grey : Colors.purple,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.purple.withOpacity(0.5),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(
                  _isPlaying ? LucideIcons.pause : LucideIcons.play,
                  color: Colors.white,
                  size: 40,
                ),
              ),
            ),
            const SizedBox(width: 32),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(LucideIcons.fastForward, color: Colors.white, size: 32),
                  onPressed: isLoading ? null : _skipForward,
                ),
                const Text('+5s', style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.bold)),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
