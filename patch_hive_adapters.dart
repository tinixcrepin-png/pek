import 'dart:io';

void main() {
  final file = File('lib/services/block_service.dart');
  var content = file.readAsStringSync();

  // 1. Add missing adapter registrations
  final oldAdapters = '''      // Register Adapters if not already registered
      if (!Hive.isAdapterRegistered(3)) {  // Changed from 0 to 3
         Hive.registerAdapter(BlockAdapter());
      }
      if (!Hive.isAdapterRegistered(1)) {
         Hive.registerAdapter(BlockTypeAdapter());
      }
      if (!Hive.isAdapterRegistered(2)) {
         Hive.registerAdapter(ChecklistItemAdapter());
      }

      _box = await Hive.openBox<Block>('blocks');''';

  final newAdapters = '''      // ── Register ALL adapters ─────────────────────────────────────────────
      if (!Hive.isAdapterRegistered(3)) Hive.registerAdapter(BlockAdapter());
      if (!Hive.isAdapterRegistered(1)) Hive.registerAdapter(BlockTypeAdapter());
      if (!Hive.isAdapterRegistered(2)) Hive.registerAdapter(ChecklistItemAdapter());
      if (!Hive.isAdapterRegistered(10)) Hive.registerAdapter(RecurrenceTypeAdapter());
      if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(IdeaFolderAdapter());

      // ── Open blocks box with corruption recovery───────────────────────────
      try {
        _box = await Hive.openBox<Block>('blocks');
        // ignore: unused_local_variable
        final _len1 = _box.values.length; // triggers decode, surfaces typeId errors early
      } catch (hiveError) {
        debugPrint('[Hive] Corrupted blocks box (\$hiveError) — purging & rebuilding...');
        try { await Hive.deleteBoxFromDisk('blocks'); } catch (_) {}
        _box = await Hive.openBox<Block>('blocks');
        debugPrint('[Hive] blocks box purged & reopened fresh.');
      }

      // ── Open idea_folders box with corruption recovery─────────────────────
      try {
        _foldersBox = await Hive.openBox<IdeaFolder>('idea_folders');
        // ignore: unused_local_variable
        final _len2 = _foldersBox.values.length;
      } catch (hiveError) {
        debugPrint('[Hive] Corrupted idea_folders box (\$hiveError) — purging...');
        try { await Hive.deleteBoxFromDisk('idea_folders'); } catch (_) {}
        _foldersBox = await Hive.openBox<IdeaFolder>('idea_folders');
        debugPrint('[Hive] idea_folders purged & reopened fresh.');
      }''';

  // Normalize line endings to find the pattern
  final normalizedContent = content.replaceAll('\r\n', '\n');
  final normalizedOldAdapters = oldAdapters.replaceAll('\r\n', '\n');

  if (!normalizedContent.contains(normalizedOldAdapters)) {
    print('ERROR: Pattern not found! Searching for partial...');
    // Try to find what's there
    final idx = normalizedContent.indexOf('Register Adapters if not already registered');
    if (idx >= 0) {
      print('Found at: $idx');
      print(normalizedContent.substring(idx, idx + 400));
    }
    exit(1);
  }

  final patchedContent = normalizedContent.replaceFirst(normalizedOldAdapters, newAdapters);
  
  // Also ensure _foldersBox is declared if not already
  if (!patchedContent.contains('late Box<IdeaFolder> _foldersBox')) {
    // Add it after the _box declaration
    final finalContent = patchedContent.replaceFirst(
      'late Box<Block> _box;',
      'late Box<Block> _box;\n  late Box<IdeaFolder> _foldersBox;'
    );
    file.writeAsStringSync(finalContent);
    print('Patched with _foldersBox declaration added.');
  } else {
    file.writeAsStringSync(patchedContent);
    print('Patched successfully (no declaration needed).');
  }
  
  print('Done!');
}
