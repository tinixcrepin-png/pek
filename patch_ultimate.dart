import 'dart:io';

void main() {
  final file = File('lib/services/block_service.dart');
  var content = file.readAsStringSync();
  
  content = content.replaceFirst(
    '''  Future<void> deleteIdeaFolder(String id) async {
    await _foldersBox.delete(id);
    notifyListeners();
  }''',
    '''  Future<void> deleteIdeaFolder(String id, {bool biometricBypassed = false}) async {
    await _foldersBox.delete(id);
    notifyListeners();
  }'''
  );

  content = content.replaceFirst(
    '''  void updateAppointment(String id, {String? title, DateTime? date, String? address, String? notes}) {
     final b = _box.get(id);
     if (b != null) {
        final m = Map<String, dynamic>.from(b.metadata ?? {});
        if (date != null) m['date'] = date.toIso8601String();
        if (address != null) m['address'] = address;
        if (notes != null) m['notes'] = notes;
        updateBlock(b.copyWith(content: title ?? b.content, metadata: m));
     }
  }''',
    '''  Future<void> updateAppointment(String id, {String? title, DateTime? date, String? address, String? notes}) async {
     final b = _box.get(id);
     if (b != null) {
        final m = Map<String, dynamic>.from(b.metadata ?? {});
        if (date != null) m['date'] = date.toIso8601String();
        if (address != null) m['address'] = address;
        if (notes != null) m['notes'] = notes;
        updateBlock(b.copyWith(content: title ?? b.content, metadata: m));
     }
  }'''
  );
  
  content = content.replaceFirst(
    '''  void setChecklistRecurrence(String blockId, String itemId, RecurrenceType? type, {int? intervalValue, List<int>? weekDays}) {}''',
    '''  Future<void> setChecklistRecurrence(String blockId, String itemId, RecurrenceType? type, {int? intervalValue, List<int>? weekDays}) async {}'''
  );
  
  file.writeAsStringSync(content);
}
