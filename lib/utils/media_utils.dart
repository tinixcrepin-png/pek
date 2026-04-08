/// Utility functions for media file handling
class MediaUtils {
  static const List<String> audioExtensions = [
    '.mp3',
    '.wav',
    '.m4a',
    '.aac',
    '.flac',
    '.ogg',
    '.wma',
    '.opus',
  ];

  static const List<String> imageExtensions = [
    '.jpg',
    '.jpeg',
    '.png',
    '.gif',
    '.bmp',
    '.webp',
    '.svg',
    '.tiff',
  ];

  /// Detect media type from file path
  static String detectMediaType(String filePath) {
    final extension = _getExtension(filePath).toLowerCase();
    
    if (audioExtensions.contains(extension)) {
      return 'audio';
    } else if (imageExtensions.contains(extension)) {
      return 'image';
    }
    
    return 'unknown';
  }

  /// Get file extension from path
  static String _getExtension(String filePath) {
    final lastDot = filePath.lastIndexOf('.');
    if (lastDot == -1) return '';
    return filePath.substring(lastDot);
  }

  /// Check if file is audio
  static bool isAudio(String filePath) {
    return detectMediaType(filePath) == 'audio';
  }

  /// Check if file is image
  static bool isImage(String filePath) {
    return detectMediaType(filePath) == 'image';
  }
}
