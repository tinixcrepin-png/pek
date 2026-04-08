import 'dart:io';

void main() {
  final file = File('lib/services/block_service.dart');
  var content = file.readAsStringSync();
  
  content = content.replaceFirst(
     'String? getMasterKeyForBlock(String blockId) => null;',
     'Uint8List? getMasterKeyForBlock(String blockId) => null;'
  );
  
  file.writeAsStringSync(content);
}
