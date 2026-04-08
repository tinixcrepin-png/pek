import 'package:flutter/material.dart';
import 'dart:typed_data';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/audio_playback_service.dart';

class AudioPlayerWidget extends StatefulWidget {
  final String filePath;
  final String? encryptionKey;   // ancienne archi (backward compat)
  final Uint8List? masterKey;    // nouvelle archi (prioritaire)
  final bool isEncrypted;
  final VoidCallback? onTap;

  const AudioPlayerWidget({
    super.key,
    required this.filePath,
    this.encryptionKey,
    this.masterKey,
    this.isEncrypted = false,
    this.onTap,
  });

  @override
  State<AudioPlayerWidget> createState() => _AudioPlayerWidgetState();
}

class _AudioPlayerWidgetState extends State<AudioPlayerWidget> {
  final AudioPlaybackService _audioService = AudioPlaybackService();
  String? _errorMessage;

  // Lecture directe depuis le service — pas d'état local redondant
  bool get _isActive => _audioService.currentFilePath == widget.filePath;
  bool get _isPlaying => _isActive && _audioService.isPlaying;
  Duration get _duration => _isActive ? _audioService.duration : Duration.zero;
  Duration get _position => _isActive ? _audioService.position : Duration.zero;

  @override
  void initState() {
    super.initState();
    _audioService.addListener(_onServiceUpdated);
  }

  void _onServiceUpdated() {
    if (mounted) setState(() {});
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
      if (mounted) setState(() => _errorMessage = 'Erreur: $e');
    }
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _audioService.removeListener(_onServiceUpdated);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_errorMessage != null) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.red.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red.withOpacity(0.3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(_errorMessage!, style: const TextStyle(color: Colors.red, fontSize: 12)),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.purple.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.purple.withOpacity(0.2)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                // Play/Pause button
                GestureDetector(
                  onTap: _togglePlayPause,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.purple.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Center(
                      child: Icon(
                        _isPlaying ? LucideIcons.pause : LucideIcons.play,
                        color: Colors.purple,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Waveform + time
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: List.generate(12, (index) {
                          final progress = _duration.inMilliseconds > 0
                              ? _position.inMilliseconds / _duration.inMilliseconds
                              : 0.0;
                          final isActive = (index / 12) <= progress;
                          return Container(
                            width: 2,
                            height: isActive ? 20 : 8,
                            decoration: BoxDecoration(
                              color: isActive ? Colors.purple : Colors.purple.withOpacity(0.3),
                              borderRadius: BorderRadius.circular(1),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(_formatDuration(_position),
                              style: const TextStyle(color: Colors.purple, fontSize: 10, fontWeight: FontWeight.w500)),
                          Text(_formatDuration(_duration),
                              style: TextStyle(color: Colors.purple.withOpacity(0.6), fontSize: 10)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // Progress slider
            const SizedBox(height: 8),
            SliderTheme(
              data: SliderThemeData(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
              ),
              child: Slider(
                value: _duration.inMilliseconds > 0
                    ? (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0)
                    : 0.0,
                onChanged: _isActive
                    ? (value) {
                        final newPos = Duration(
                          milliseconds: (value * _duration.inMilliseconds).toInt(),
                        );
                        _audioService.seek(newPos);
                      }
                    : null,
                activeColor: Colors.purple,
                inactiveColor: Colors.purple.withOpacity(0.2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
