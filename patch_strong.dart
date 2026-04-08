import 'dart:io';

void main() {
  final file = File('lib/services/block_service.dart');
  var content = file.readAsStringSync();
  
  // Fix createIdeaFolder missing updatedAt
  content = content.replaceAll(
    'updatedAt: DateTime.now(), isPinned: false, cryptoSalt: null, passwordHash: null, encryptedMasterKeyByWords: null, encryptedMasterKeyByPin: null, isBiometricEnabled: false, isValidated: true',
    'cryptoSalt: null, passwordHash: null, encryptedMasterKeyByWords: null, encryptedMasterKeyByPin: null, isBiometricEnabled: false, isValidated: true'
  );
  
  // Fix addReminder duplicate
  content = content.replaceFirst('    void addReminder(String blockId, Reminder reminder) {}\n', '');
  
  // Fix setBlockRecurrence signature
  content = content.replaceAll(
    "void setBlockRecurrence(String id, {int frequency = 1, String unit = 'days', List<int>? weekDays}) {}",
    "Future<void> setBlockRecurrence(String id, {int frequency = 1, String unit = 'days', List<int>? weekDays}) async {}"
  );
  
  file.writeAsStringSync(content);
}
