import 'dart:io';
import 'dart:async';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class AudioRecordingService {
  final AudioRecorder _audioRecorder = AudioRecorder();
  String? _tempPath;

  /// Demander les permissions système de façon asynchrone
  Future<bool> checkPermission() async {
    final status = await Permission.microphone.request();
    return status == PermissionStatus.granted;
  }

  /// Démarrer un enregistrement
  Future<void> startRecording() async {
    if (await checkPermission()) {
      final tempDir = await getTemporaryDirectory();
      // Création d'un fichier temporaire brutal (.m4a)
      _tempPath = '${tempDir.path}/pek_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      
      await _audioRecorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: _tempPath!,
      );
    } else {
      throw Exception('Microphone permission not granted');
    }
  }

  /// Récupérer le Stream de l'onde sonore pour animer la UI
  Stream<Amplitude> getAmplitudeStream() {
    return _audioRecorder.onAmplitudeChanged(const Duration(milliseconds: 50));
  }

  Future<void> pause() async {
    await _audioRecorder.pause();
  }

  Future<void> resume() async {
    await _audioRecorder.resume();
  }

  /// Stop recording and return raw path. 
  /// The UI must delete this temp file after `BlockService` processes it.
  Future<String?> stopRecording() async {
    return await _audioRecorder.stop();
  }
  
  /// Annuler brutalement un enregistrement
  /// Fallback sur _tempPath si stop() retourne null (ex: crash du recorder)
  Future<void> cancelRecording() async {
    final path = await _audioRecorder.stop() ?? _tempPath;
    if (path != null) {
      final file = File(path);
      if (await file.exists()) await file.delete();
    }
  }

  void dispose() {
    _audioRecorder.dispose();
  }
}
