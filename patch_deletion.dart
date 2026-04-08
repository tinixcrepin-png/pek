import 'dart:io';

void main() {
  final file = File('lib/services/block_service.dart');
  var content = file.readAsStringSync();
  
  if (!content.contains("import 'dart:typed_data';")) {
     content = content.replaceFirst(
        "import 'package:flutter/material.dart';",
        "import 'package:flutter/material.dart';\nimport 'dart:typed_data';"
     );
  }
  
  // Remove the duplicated updateAppointment
  content = content.replaceFirst(
    '''  Future<void> updateAppointment(String id, {String? title, DateTime? date, String? address, String? notes}) async {
     final b = _box.get(id);
     if (b != null) {
        final m = Map<String, dynamic>.from(b.metadata ?? {});
        if (date != null) m['date'] = date.toIso8601String();
        if (address != null) m['address'] = address;
        if (notes != null) m['notes'] = notes;
        updateBlock(b.copyWith(content: title ?? b.content, metadata: m));
     }
  }''',
    ''
  );
  
  file.writeAsStringSync(content);
}
