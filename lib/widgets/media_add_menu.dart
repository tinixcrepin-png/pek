import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import '../services/block_service.dart';
import '../services/biometric_service.dart';
/// Menu for adding multimedia (images or audio) to a block
class MediaAddMenu extends StatelessWidget {
  final String parentId;
  final VoidCallback? onImageAdded;
  final VoidCallback? onAudioAdded;

  const MediaAddMenu({
    super.key,
    required this.parentId,
    this.onImageAdded,
    this.onAudioAdded,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      onSelected: (value) {
        if (value == 'image') {
          _addImages(context);
        } else if (value == 'audio') {
          _addAudio(context);
        }
      },
      itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
        const PopupMenuItem<String>(
          value: 'image',
          child: Row(
            children: [
              Icon(LucideIcons.image, size: 18, color: Colors.cyan),
              SizedBox(width: 12),
              Text('Image'),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'audio',
          child: Row(
            children: [
              Icon(LucideIcons.music, size: 18, color: Colors.purple),
              SizedBox(width: 12),
              Text('Audio'),
            ],
          ),
        ),
      ],
      child: Icon(
        LucideIcons.plus,
        size: 20,
        color: Colors.grey,
      ),
    );
  }

  Future<void> _addImages(BuildContext context) async {
    try {
      final ImagePicker picker = ImagePicker();
      // Wrapper FilePicker : évite le déclenchement biométrique lors du passage en arrière-plan
      BiometricService.isInsideSecureZone = true;
      List<XFile> images;
      try {
        images = await picker.pickMultiImage(
          maxWidth: 1920,
          maxHeight: 1920,
          imageQuality: 85,
        );
      } finally {
        BiometricService.isInsideSecureZone = false;
      }

      if (images.isNotEmpty && context.mounted) {
        final filePaths = images.map((img) => img.path).toList();

        await context.read<BlockService>().createSample(
          filePaths: filePaths,
          mediaType: 'image',
          parentId: parentId,
        );

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${images.length} image${images.length > 1 ? 's' : ''} ajoutée${images.length > 1 ? 's' : ''} !'),
              duration: const Duration(seconds: 2),
            ),
          );
          onImageAdded?.call();
        }
      }
    } catch (e) {
      if (context.mounted) {
        final msg = e is FolderLockedException ? '🔒 ${e.message}' : 'Erreur: $e';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: e is FolderLockedException ? Colors.orange : Colors.red),
        );
      }
    }
  }

  Future<void> _addAudio(BuildContext context) async {
    try {
      // Wrapper FilePicker : évite le déclenchement biométrique lors du passage en arrière-plan
      BiometricService.isInsideSecureZone = true;
      FilePickerResult? result;
      try {
        result = await FilePicker.platform.pickFiles(
          type: FileType.audio,
          allowMultiple: false,
        );
      } finally {
        BiometricService.isInsideSecureZone = false;
      }

      if (result != null && result.files.isNotEmpty && context.mounted) {
        final audioPath = result.files.first.path;
        if (audioPath != null) {
          await context.read<BlockService>().createSample(
            filePaths: [audioPath],
            mediaType: 'audio',
            parentId: parentId,
          );

          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Fichier audio ajouté !'),
                duration: Duration(seconds: 2),
              ),
            );
            onAudioAdded?.call();
          }
        }
      }
    } catch (e) {
      if (context.mounted) {
        final msg = e is FolderLockedException ? '🔒 ${e.message}' : 'Erreur: $e';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: e is FolderLockedException ? Colors.orange : Colors.red),
        );
      }
    }
  }
}
