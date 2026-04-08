import 'dart:async';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import '../services/audio_recording_service.dart';

class AudioRecorderToolbar extends StatefulWidget {
  final Function(String? filePath) onFinished;
  final VoidCallback onCancel;
  final Color? accentColor;

  const AudioRecorderToolbar({
    super.key,
    required this.onFinished,
    required this.onCancel,
    this.accentColor,
  });

  @override
  State<AudioRecorderToolbar> createState() => _AudioRecorderToolbarState();
}

class _AudioRecorderToolbarState extends State<AudioRecorderToolbar> {
  final AudioRecordingService _recordingService = AudioRecordingService();
  bool _isProcessing = false;
  bool _isPaused = false;
  
  int _secondsElapsed = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startRecording();
  }

  Future<void> _startRecording() async {
    try {
      await _recordingService.startRecording();
      _startTimer();
    } catch (e) {
      // Permission denied or other error
      debugPrint('Audio start failed: $e');
      widget.onCancel();
    }
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!_isPaused && mounted) {
        setState(() {
          _secondsElapsed++;
        });
      }
    });
  }

  String _formatTime(int seconds) {
    final m = (seconds / 60).floor().toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _togglePause() async {
    if (_isPaused) {
      await _recordingService.resume();
      setState(() => _isPaused = false);
    } else {
      await _recordingService.pause();
      setState(() => _isPaused = true);
    }
  }

  Future<void> _stopAndSave() async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);
    
    _timer?.cancel();
    
    final path = await _recordingService.stopRecording();
    widget.onFinished(path);
  }

  Future<void> _cancel() async {
    _timer?.cancel();
    await _recordingService.cancelRecording();
    widget.onCancel();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recordingService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF2C2C2E).withOpacity(0.95), // Translucide dark
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: _isProcessing 
        ? Center(
            child: SizedBox(
              width: 24, height: 24,
              child: CircularProgressIndicator(strokeWidth: 2, color: widget.accentColor ?? Colors.purpleAccent),
            ),
          )
        : Row(
            children: [
              // Cancel
              GestureDetector(
                onTap: _cancel,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  child: const Icon(Icons.close, color: Colors.white54, size: 20),
                ),
              ),
              const SizedBox(width: 8),
              
              // Timer
              SizedBox(
                width: 48,
                child: Text(
                  _formatTime(_secondsElapsed),
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'Courier', // Monospace for timer stability
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              
              // Waveform (StreamBuilder)
              Expanded(
                child: StreamBuilder<Amplitude>(
                  stream: _recordingService.getAmplitudeStream(),
                  builder: (context, snapshot) {
                    double ampValue = -40.0;
                    if (snapshot.hasData && !_isPaused) {
                      ampValue = snapshot.data!.current;
                    }
                    // Normalize standard voice range
                    final double normalized = ((ampValue + 40) / 40).clamp(0.0, 1.0);
                    
                    // Create an equalizer-like spectrum
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: List.generate(8, (index) {
                        final variance = [0.4, 0.7, 1.0, 0.8, 0.5, 0.9, 0.6, 0.3][index];
                        final barColor = widget.accentColor ?? Colors.purpleAccent;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 100),
                          width: 4,
                          height: 4 + (normalized * variance * 28), // 4 to 32
                          decoration: BoxDecoration(
                            color: _isPaused ? Colors.white24 : barColor.withOpacity(0.8),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        );
                      }),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              
              // Pause/Resume
              GestureDetector(
                onTap: _togglePause,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    _isPaused ? Icons.play_arrow : Icons.pause, 
                    color: Colors.white70, 
                    size: 20
                  ),
                ),
              ),
              
              // Stop (Red Square)
              GestureDetector(
                onTap: _stopAndSave,
                child: Container(
                  width: 32,
                  height: 32,
                  margin: const EdgeInsets.only(left: 4),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withOpacity(0.9),
                    borderRadius: BorderRadius.circular(8), // Slightly rounded square
                  ),
                  child: const Center(
                    child: Icon(Icons.stop, color: Colors.white, size: 18),
                  ),
                ),
              ),
            ],
          ),
    );
  }
}
