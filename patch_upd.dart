import 'dart:io';

void main() {
  final file = File('lib/services/block_service.dart');
  var content = file.readAsStringSync();
  
  content = content.replaceFirst(
     RegExp(r'void updateAppointment.*\n?.*'),
     '''
  void updateAppointment(String id, {String? title, DateTime? date, String? address, String? notes}) {
     final b = _box.get(id);
     if (b != null) {
        final m = Map<String, dynamic>.from(b.metadata ?? {});
        if (date != null) m['date'] = date.toIso8601String();
        if (address != null) m['address'] = address;
        if (notes != null) m['notes'] = notes;
        updateBlock(b.copyWith(content: title ?? b.content, metadata: m));
     }
  }
     '''
  );
  
  file.writeAsStringSync(content);
}
