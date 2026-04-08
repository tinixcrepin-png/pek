import 'dart:io';

void main() {
  final file = File('lib/services/block_service.dart');
  var content = file.readAsStringSync();
  
  content = content.replaceFirst(
    '''  Future<IdeaFolder> createIdeaFolder(String name, {String? parentFolderId}) async {
    final f = IdeaFolder(id: const Uuid().v4(), name: name, parentFolderId: parentFolderId, createdAt: DateTime.now(), updatedAt: DateTime.now(), isPinned: false, cryptoSalt: null,
passwordHash: null, encryptedMasterKeyByWords: null, encryptedMasterKeyByPin: null, isBiometricEnabled: false, isValidated: true);
    await _foldersBox.put(f.id, f);
    notifyListeners();
    return f;
  }''',
    '''  Future<IdeaFolder> createIdeaFolder(String name, {String? parentFolderId}) async {
    final f = IdeaFolder(id: const Uuid().v4(), name: name, parentFolderId: parentFolderId, createdAt: DateTime.now(), cryptoSalt: null,
passwordHash: null, encryptedMasterKeyByWords: null, encryptedMasterKeyByPin: null, isBiometricEnabled: false, isValidated: true);
    await _foldersBox.put(f.id, f);
    notifyListeners();
    return f;
  }'''
  );
  
  content = content.replaceFirst(
    '''  Future<void> updateIdeaFolder(IdeaFolder folder) async {
    await _foldersBox.put(folder.id, folder.copyWith(updatedAt: DateTime.now()));
    notifyListeners();
  }''',
    '''  Future<void> updateIdeaFolder(IdeaFolder folder) async {
    await _foldersBox.put(folder.id, folder);
    notifyListeners();
  }'''
  );
  
  content = content.replaceFirst(
    '''  void toggleIdeaFolderPin(String id) {
    final f = _foldersBox.get(id);
    if (f != null) {
      _foldersBox.put(id, f.copyWith(isPinned: !f.isPinned));
      notifyListeners();
    }
  }''',
    '''  void toggleIdeaFolderPin(String id) {
    final f = _foldersBox.get(id);
    if (f != null) {
      _foldersBox.put(id, f.copyWith(
        pinnedAt: f.pinnedAt == null ? DateTime.now() : null,
        clearPinnedAt: f.pinnedAt != null,
      ));
      notifyListeners();
    }
  }'''
  );
  
  content = content.replaceFirst(
     "type: mediaType == 'audio' ? BlockType.audio : BlockType.image,",
     "type: BlockType.sample,"
  );
  
  content = content.replaceFirst(
     "void setBlockRecurrence(String id, {int frequency = 1, String unit = 'days', List<int>? weekDays}) {}",
     "Future<void> setBlockRecurrence(String id, {int frequency = 1, String unit = 'days', List<int>? weekDays}) async {}"
  );
  
  content = content.replaceFirst(
     "void removeReminder(String blockId, String reminderId) {}\n",
     ""
  );

  file.writeAsStringSync(content);
}
