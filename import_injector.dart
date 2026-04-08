import 'dart:io';

void main() {
  final file = File('lib/services/block_service.dart');
  var content = file.readAsStringSync();
  
  if (!content.contains("import '../models/idea_folder_model.dart';")) {
     content = content.replaceFirst("import '../models/block_model.dart';", "import '../models/block_model.dart';\nimport '../models/idea_folder_model.dart';\nimport '../models/agenda_event_model.dart';");
  }
  
  file.writeAsStringSync(content);
}
