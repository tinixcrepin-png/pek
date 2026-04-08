import 'dart:io';

void main() {
  final file = File('lib/services/block_service.dart');
  var content = file.readAsStringSync();
  
  if (!content.contains("import 'dart:typed_data';")) {
     content = content.replaceFirst("import 'package:hive/hive.dart';", "import 'package:hive/hive.dart';\nimport 'dart:typed_data';");
  }
  
  content = content.replaceFirst(
     'String? getUnlockedMasterKey(String folderId) => _unlockedFolders[folderId];',
     'Uint8List? getUnlockedMasterKey(String folderId) => null;'
  );
  
  content = content.replaceFirst(
     '''  void validateAndSeal(String folderId) {
    final f = _foldersBox.get(folderId);
    if (f != null) {
      _foldersBox.put(folderId, f.copyWith(isValidated: true));
      notifyListeners();
    }
  }''',
     'bool validateAndSeal(String folderId, String pin) => false;'
  );
  
  file.writeAsStringSync(content);
}
