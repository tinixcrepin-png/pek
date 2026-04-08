import 'dart:io';

void main() {
  final file = File('lib/services/block_service.dart');
  var content = file.readAsStringSync();
  
  if (!content.contains('class FolderLockedException')) {
     content += '\n\nclass FolderLockedException implements Exception { final String message; FolderLockedException([this.message = "Dossier verrouillé"]); }\n';
  }
  
  file.writeAsStringSync(content);
}
