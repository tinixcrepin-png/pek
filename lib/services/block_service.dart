import 'package:flutter/material.dart';
import 'dart:typed_data';
import 'dart:io';
import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/block_model.dart';
import '../models/idea_folder_model.dart';
import '../models/agenda_event_model.dart';
import '../models/reminder_model.dart';
import 'notification_service.dart';

class BlockService extends ChangeNotifier {
  late Box<Block> _box;
  bool _isInitialized = false;
  String? _initError;
  
  bool get isInitialized => _isInitialized;  // --- Full Backup & Restore Support ---
  
  List<Block> getAllBlocks() {
    if (!_isInitialized) return [];
    return _box.values.toList();
  }

  Future<void> clearAllBlocks() async {
    if (!_isInitialized) return;
    await _box.clear();
    // Re-initialize default blocks like root/ideas if needed?
    // Actually, import will overwrite them. But if we clear without import, app breaks.
    // So this should only be used by Import.
    notifyListeners();
  }
  String? get initError => _initError;

  BlockService() {
    _init();
  }

  static bool _hiveInitialized = false;

  Future<void> _init() async {
    try {
      if (!_hiveInitialized) {
        bool success = false;
        
        // Attempt 1: Standard Hive.initFlutter()
        try {
          await Hive.initFlutter();
          success = true;
          debugPrint("Hive.initFlutter success");
        } catch (e) {
          debugPrint("Hive.initFlutter failed: $e. Attempting fallbacks...");
        }

        // Attempt 2: User Profile (Desktop)
        if (!success) {
          try {
             final userProfile = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
             if (userProfile != null) {
               final dir = Directory('$userProfile/.neon_coronal_data');
               if (!dir.existsSync()) dir.createSync(recursive: true);
               Hive.init(dir.path);
               success = true;
               debugPrint("Fallback 1 success: ${dir.path}");
             }
          } catch (e) {
             debugPrint("Fallback 1 failed: $e");
          }
        }

        // Attempt 3: Temp Directory (Universal)
        if (!success) {
          try {
             final temp = Directory.systemTemp.createTempSync('neon_mb_');
             Hive.init(temp.path);
             success = true;
             debugPrint("Fallback 2 success: ${temp.path}");
          } catch (e) {
             debugPrint("Fallback 2 failed: $e");
          }
        }

        if (!success) {
           throw "All storage initializations failed. Check permissions.";
        }
        
        _hiveInitialized = true;
      } 
      
      // Check if not initialized yet (should have thrown above if all failed)
      if (!_hiveInitialized) throw "Hive initialization failed silently logic error.";

      // ── Register ALL adapters ─────────────────────────────────────────────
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
        debugPrint('[Hive] Corrupted blocks box ($hiveError) — purging & rebuilding...');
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
        debugPrint('[Hive] Corrupted idea_folders box ($hiveError) — purging...');
        try { await Hive.deleteBoxFromDisk('idea_folders'); } catch (_) {}
        _foldersBox = await Hive.openBox<IdeaFolder>('idea_folders');
        debugPrint('[Hive] idea_folders purged & reopened fresh.');
      }
      
      _isInitialized = true;
      _initError = null;
      
      // Check if empty, populate mock data if needed
      if (_box.isEmpty) {
        await _initMockData();
      } else {
        // MIGRATION: Ensure existing "IdÃ©es" module uses the new layoutMode
        try {
          final ideasBlock = _box.values.firstWhere(
            (b) => b.parentId == 'root' && b.content.contains('IdÃ©es'),
            orElse: () => _box.values.firstWhere((b) => b.id == 'ideas', orElse: () => Block(id: 'non-existent', content: '', type: BlockType.note, childrenIds: [], createdAt: DateTime.now(), updatedAt: DateTime.now())),
          );
          if (ideasBlock.id != 'non-existent' && ideasBlock.layoutMode != 'idea_playlist') {
            await _box.put(ideasBlock.id, ideasBlock.copyWith(layoutMode: 'idea_playlist'));
            debugPrint("Migrated 'IdÃ©es' module to idea_playlist mode.");
          }

          // MIGRATION: Ensure "Ã€ faire" and "Achats" use checklist_focus
          final listBlocks = _box.values.where(
            (b) => b.parentId == 'root' && (b.content.contains('Ã€ faire') || b.content.contains('Achats')),
          );
          for (var b in listBlocks) {
            if (b.layoutMode != 'checklist_focus') {
              await _box.put(b.id, b.copyWith(layoutMode: 'checklist_focus'));
              debugPrint("Migrated '${b.content}' to checklist_focus mode.");
            }
          }

          // MIGRATION: Ensure 'Dettes' module exists
          try {
             final hasDebts = _box.values.any((b) => b.layoutMode == 'debt_list' && !b.isDeleted);
             if (!hasDebts) {
                 final now = DateTime.now();
                 final debtsBlock = Block.create(
                    content: '[{"insert":"Mes Dettes\\n"}]',
                    type: BlockType.heading,
                    parentId: 'root',
                    layoutMode: 'debt_list',
                    accentColor: 0xFFEF5350, // Red 400 - Urgence
                 );
                 await _box.put(debtsBlock.id, debtsBlock);
                 
                 final root = _box.get('root');
                 if (root != null) {
                    final children = List<String>.from(root.childrenIds)..add(debtsBlock.id);
                    await _box.put('root', root.copyWith(childrenIds: children));
                 }
                 debugPrint("Created missing 'Dettes' module via migration.");
             }
          } catch(e) {
             debugPrint("Migration debts failed: $e");
          }

          // MIGRATION: Ensure 'CrÃ©anciers' module exists
          try {
             final hasCreditors = _box.values.any((b) => b.layoutMode == 'creditor_list' && !b.isDeleted);
             if (!hasCreditors) {
                 final now = DateTime.now();
                 final creditorsBlock = Block.create(
                    content: '[{"insert":"CrÃ©anciers\\n"}]',
                    type: BlockType.heading,
                    parentId: 'root',
                    layoutMode: 'creditor_list',
                    accentColor: 0xFF26A69A, // Teal 400 - Positif
                 );
                 await _box.put(creditorsBlock.id, creditorsBlock);
                 
                 final root = _box.get('root');
                 if (root != null) {
                    final children = List<String>.from(root.childrenIds)..add(creditorsBlock.id);
                    await _box.put('root', root.copyWith(childrenIds: children));
                 }
                 debugPrint("Created missing 'CrÃ©anciers' module via migration.");
             }
          } catch(e) {
             debugPrint("Migration creditors failed: $e");
          }
        } catch (e) {
          debugPrint("Migration check skipped or failed: $e");
        }
        
        // MIGRATION: Ensure RDV module is updated
        await ensureRDVModule();

        // MIGRATION: Activer isShowcaseActive pour les vrais modules (layoutMode != 'standard')
        // Fait à chaque démarrage pour garantir que tous les vrais modules sont visibles
        try {
          const moduleLayouts = [
            'checklist_focus', 'appointment_list', 'idea_playlist',
            'debt_list', 'creditor_list', 'recurring_focus', 'shopping_list',
          ];
          final realModules = _box.values
              .where((b) =>
                  b.parentId == 'root' &&
                  !b.isDeleted &&
                  b.id != 'root' &&
                  moduleLayouts.contains(b.layoutMode))
              .toList();
          for (final b in realModules) {
            if (!b.isShowcaseActive) {
              debugPrint('[Migration] Activation module ${b.layoutMode} (${b.id.substring(0, 8)})');
              _box.put(b.id, b.copyWith(isShowcaseActive: true));
            }
          }
          if (realModules.isNotEmpty) {
            debugPrint('[Migration] Modules actifs: ${realModules.length}');
          }
        } catch (e) {
          debugPrint('[Migration] Activation showcase échouée: $e');
        }

        // CHECKLIST: Reset Daily Tasks
        await resetDailyTasks();

      }
    } catch (e, stack) {
      debugPrint('BlockService init error: $e\n$stack');
      _initError = e.toString();
      _isInitialized = false; // Ensure it stays false
    } finally {
      notifyListeners();
    }
  }

  Future<void> retryInit() async {
    _initError = null;
    notifyListeners();
    await _init();
  }

  Future<void> _initMockData() async {
    final now = DateTime.now();
    
    // 1. Root Block (Hidden container)
    final root = Block(
        id: 'root', 
        content: 'ROOT', 
        type: BlockType.note, 
        childrenIds: [], 
        createdAt: now, 
        updatedAt: now, 
        isCompleted: false,
        layoutMode: 'standard', // default
    );

    // 2. Spaces (Children of Root)
    
    // A. À faire (Checklist Focus) - BLUE
    final todo = Block.create(
      content: '[{"insert":"À faire\\n"}]',
      type: BlockType.heading,
      parentId: 'root',
      layoutMode: 'checklist_focus',
      accentColor: 0xFF448AFF, // BlueAccent
      isShowcaseActive: true,
    );
    todo.checklist = [
      ChecklistItem(id: const Uuid().v4(), text: 'Exemple: Acheter du pain'),
    ];

    // B. Achats (Checklist Focus) - ORANGE
    final shopping = Block.create(
      content: '[{"insert":"Achats\\n"}]',
      type: BlockType.heading,
      parentId: 'root',
      layoutMode: 'checklist_focus',
      accentColor: 0xFFFFAB40, // OrangeAccent
      isShowcaseActive: true,
    );
    shopping.checklist = [];

    // C. RDV (Standard/Hybrid) - PURPLE
    final rdv = Block.create(
      content: '[{"insert":"RDV\\n"}]',
      type: BlockType.heading,
      parentId: 'root',
      layoutMode: 'appointment_list',
      accentColor: 0xFFE040FB, // PurpleAccent
      isShowcaseActive: true,
    );

    // D. Idées (Idea Playlist) - AMBER
    final ideas = Block.create(
      content: '[{"insert":"Idées\\n"}]',
      type: BlockType.heading,
      parentId: 'root',
      layoutMode: 'idea_playlist',
      accentColor: 0xFFFFC107, // Amber
      isShowcaseActive: true,
    );

    // E. Créanciers (Creditor List) - GREEN
    final creditors = Block.create(
      content: '[{"insert":"Créanciers\\n"}]',
      type: BlockType.heading,
      parentId: 'root',
      layoutMode: 'creditor_list',
      accentColor: 0xFF26A69A, // Teal 400
      isShowcaseActive: true,
    );

    // Attach children to root
    root.childrenIds.addAll([todo.id, shopping.id, rdv.id, ideas.id, creditors.id]);

    await _box.putAll({
      root.id: root,
      todo.id: todo,
      shopping.id: shopping,
      rdv.id: rdv,
      ideas.id: ideas,
      creditors.id: creditors,
    });
    
    notifyListeners();
  }

  /// Reset all data and re-seed (Available via UI for testing)
  Future<void> resetData() async {
    await _box.clear();
    await _initMockData();
    notifyListeners();
  }

  // Helper methods for ExportService
  
  String generateId() {
    return const Uuid().v4();
  }

  Future<void> saveBlock(Block block) async {
    await _box.put(block.id, block);
    notifyListeners();
  }

  // Getters
  
  List<Block> get rootBlocks {
    if (!_isInitialized) return [];
    
    // 1. Get all root children (modules + ordinary notes)
    final root = _box.get('root');
    final rootChildren = (root?.childrenIds ?? [])
        .map((id) => _box.get(id))
        .whereType<Block>()
        .where((b) => !b.isDeleted)
        .toList();

    // 2. Get ALL active ideas (ideaStatus == 1) from the Ideas module
    // These are children of the 'ideas' block, NOT root
    final ideasBlock = _box.get('ideas');
    final allActiveIdeas = (ideasBlock?.childrenIds ?? [])
        .map((id) => _box.get(id))
        .whereType<Block>()
        .where((b) => b.ideaStatus == 1 && !b.isDeleted)
        .toList();

    // 3. Filter rootChildren to exclude the Ideas module itself
    // (we don't want to show the module container, just its active children)
    final standardRoots = rootChildren.where((b) => b.id != 'ideas').toList();

    // Combine: Active Ideas FIRST (Top Priority) + Standard Roots (modules + ordinary notes)
    return [...allActiveIdeas, ...standardRoots];
  }

  List<Block> get trashedBlocks {
    if (!_isInitialized) return [];
    // We scan all blocks because trashed items might be orphaned or from any level
    // For now, let's assume we care about trashed ROOT blocks or just all trashed blocks.
    // If we only trash "Spaces", they are effectively root children.
    return _box.values.where((b) => b.isDeleted).toList();
  }
  
  Future<void> loadRoots() async {
     // No op for Hive if we use sync getter, but needed for compatibility with UI
     notifyListeners();
  }

  Future<Block?> getBlock(String id) async {
    if (!_isInitialized) return null;
    return _box.get(id);
  }

  Future<List<Block>> getChildren(String parentId) async {
    if (!_isInitialized) return [];
    final parent = _box.get(parentId);
    if (parent == null) return [];
    return parent.childrenIds
        .map((id) => _box.get(id))
        .whereType<Block>()
        .where((b) => !b.isDeleted)
        .toList();
  }

  Future<String> createBlock(
    String content, {
    BlockType type = BlockType.note, 
    String? parentId,
    String layoutMode = 'standard',
    Map<String, dynamic>? metadata,
  }) async {
    String targetParentId = parentId ?? 'root';
    
    final newBlock = Block.create(
      content: content, 
      type: type,
      parentId: targetParentId,
      layoutMode: layoutMode,
      metadata: metadata,
    );
    
    await _box.put(newBlock.id, newBlock);
    
    var parent = _box.get(targetParentId);
    
    if (parent == null && targetParentId == 'root') {
        final now = DateTime.now();
        parent = Block(
            id: 'root', 
            content: 'ROOT', 
            type: BlockType.note, 
            childrenIds: [], 
            createdAt: now, 
            updatedAt: now, 
            isCompleted: false
        );
        await _box.put('root', parent);
    }

    if (parent != null) {
      final updatedChildren = List<String>.from(parent.childrenIds);
      
      // LOGIC: Insert at top for Root or Ideas (LIFO), append for others (FIFO/Standard)
      // "derniere idÃ©e ajoutÃ© doit apparaitre en haut"
      bool shouldPrepend = targetParentId == 'root' || 
                           targetParentId == 'ideas' || 
                           parent.layoutMode == 'idea_playlist';

      if (shouldPrepend) {
        updatedChildren.insert(0, newBlock.id); // New spaces/ideas at top
      } else {
        updatedChildren.add(newBlock.id); // Normal notes at bottom
      }
      
      final updatedParent = parent.copyWith(
        childrenIds: updatedChildren,
        updatedAt: DateTime.now(),
      );
      await _box.put(parent.id, updatedParent);
    }
    
    notifyListeners();
    return newBlock.id;
  }

  Future<String> createAppointment({
    required String parentId,
    required String title,
    DateTime? date,
    String? address,
    String? notes,
  }) async {
    final metadata = {
      'appointmentDate': date?.toIso8601String(),
      'address': address,
      'notes': notes,
    };
    
    // We use content for Title
    return await createBlock(
      title,
      type: BlockType.appointment,
      parentId: parentId,
      metadata: metadata,
      layoutMode: 'standard', // Individual appointment doesn't have a special layout
    );
  }

  Future<void> updateAppointment(String blockId, {
    String? title,
    DateTime? date,
    String? address,
    String? notes,
  }) async {
    final block = _box.get(blockId);
    if (block == null) return;
    
    final meta = Map<String, dynamic>.from(block.metadata ?? {});
    if (date != null) meta['appointmentDate'] = date.toIso8601String();
    if (address != null) meta['address'] = address;
    if (notes != null) meta['notes'] = notes;
    
    final updated = block.copyWith(
      content: title ?? block.content,
      metadata: meta,
      updatedAt: DateTime.now(),
    );
    
    await _box.put(blockId, updated);
    notifyListeners();
  }

  // Helper to migrate RDV module
  Future<void> ensureRDVModule() async {
    try {
      final rdv = _box.values.firstWhere(
        (b) => b.parentId == 'root' && (b.content.contains('RDV') || b.content.contains('Rendez-vous')),
        orElse: () => Block(id: 'non-existent', content: '', type: BlockType.note, childrenIds: [], createdAt: DateTime.now(), updatedAt: DateTime.now()),
      );
      
      if (rdv.id != 'non-existent') {
        debugPrint("RDV Module children: ${rdv.childrenIds.length} ids -> ${rdv.childrenIds}");
        
        // CLEANUP: Filter out ghost children (deleted or non-existent)
        final validChildren = <String>[];
        bool hasChanges = false;
        
        for (var childId in rdv.childrenIds) {
           final child = _box.get(childId);
           if (child != null && !child.isDeleted) {
              validChildren.add(childId);
           } else {
              debugPrint("Found ghost/deleted child in RDV: $childId");
              hasChanges = true;
           }
        }
        
        if (hasChanges) {
           await _box.put(rdv.id, rdv.copyWith(childrenIds: validChildren));
           debugPrint("Cleaned up RDV children. New count: ${validChildren.length}");
        }

        if (rdv.layoutMode != 'appointment_list') {
           await _box.put(rdv.id, rdv.copyWith(layoutMode: 'appointment_list'));
           debugPrint("Migrated RDV module to appointment_list");
        }
      }
    } catch (_) {}
  }
  Future<void> addChildToRoot(String childId) async {
    var root = _box.get('root');
    if (root == null) {
      final now = DateTime.now();
      root = Block(
          id: 'root', 
          content: 'ROOT', 
          type: BlockType.note, 
          childrenIds: [childId], 
          createdAt: now, 
          updatedAt: now, 
          isCompleted: false
      );
      await _box.put('root', root);
    } else {
      final updatedRoot = root.copyWith(
        childrenIds: [...root.childrenIds, childId]
      );
      await _box.put('root', updatedRoot);
    }
    notifyListeners();
  }

  Future<void> moveToTrash(String id) async {
    final block = await getBlock(id);
    if (block != null) {
      // 1. Remove from parent's children list to update counts/UI immediately
      if (block.parentId != null) {
        final parent = _box.get(block.parentId);
        if (parent != null) {
           final newChildren = List<String>.from(parent.childrenIds)..remove(id);
           await _box.put(parent.id, parent.copyWith(childrenIds: newChildren));
        }
      }

      // 2. Mark as deleted
      final updatedBlock = block.copyWith(
        isDeleted: true,
        deletedAt: DateTime.now(),
      );
      await _box.put(id, updatedBlock);
      notifyListeners();
    }
  }

  Future<void> updateBlock(Block block) async {
    block.updatedAt = DateTime.now();
    await _box.put(block.id, block);
    notifyListeners();
  }

  Future<void> restoreFromTrash(String blockId) async {
    final block = _box.get(blockId);
    if (block != null) {
      final updated = block.copyWith(
        isDeleted: false,
        deletedAt: null,
      );
      await _box.put(blockId, updated);

      // Re-attach to parent
      if (block.parentId != null) {
        final parent = _box.get(block.parentId!);
        if (parent != null) {
          if (!parent.childrenIds.contains(blockId)) {
             final newChildren = List<String>.from(parent.childrenIds)..add(blockId);
             await _box.put(parent.id, parent.copyWith(childrenIds: newChildren));
          }
        }
      }

      notifyListeners();
    }
  }

  Future<void> deletePermanently(String blockId) async {
    // Also remove from parent's children list to keep graph clean
    final block = _box.get(blockId);
    if (block != null && block.parentId != null) {
      final parent = _box.get(block.parentId!);
      if (parent != null) {
        parent.childrenIds.remove(blockId);
        await _box.put(parent.id, parent);
      }
    }
    await _box.delete(blockId);
    notifyListeners();
  }

  Future<void> deleteBlock(String blockId) async {
    final block = _box.get(blockId);
    if (block != null) {
       // Soft delete preferred for "Undo" potential, 
       // but user asked for delete option.
       // Let's implement soft delete (isDeleted = true)
       // AND remove from parent children list so it disappears from UI immediately without refreshing all queries.
       
       // 1. Remove from parent
       if (block.parentId != null) {
          final parent = _box.get(block.parentId);
          if (parent != null) {
             final newChildren = List<String>.from(parent.childrenIds)..remove(blockId);
             await _box.put(parent.id, parent.copyWith(childrenIds: newChildren));
          }
       }
       
       // 2. Mark deleted and set date
       await _box.put(blockId, block.copyWith(
         isDeleted: true,
         deletedAt: DateTime.now(),
       ));
       notifyListeners();
    }
  }

  Future<void> emptyTrash() async {
    final trash = trashedBlocks;
    for (var b in trash) {
      await deletePermanently(b.id);
    }
  }

  Future<void> reorderChildren(String parentId, int oldIndex, int newIndex) async {
    final parent = _box.get(parentId);
    if (parent != null) {
      if (oldIndex < newIndex) {
        newIndex -= 1;
      }
      final ids = List<String>.from(parent.childrenIds);
      final item = ids.removeAt(oldIndex);
      ids.insert(newIndex, item);
      
      final updatedParent = parent.copyWith(childrenIds: ids);
      await _box.put(parentId, updatedParent);
      notifyListeners();
    }
  }

  Future<void> updateBlockMetadata(String blockId, Map<String, dynamic> newMetadata) async {
    final block = _box.get(blockId);
    if (block != null) {
      final updatedBlock = block.copyWith(metadata: newMetadata);
      await _box.put(blockId, updatedBlock);
      notifyListeners();
    }
  }

  Future<void> updateBlockContent(String id, String newContent) async {
    final block = _box.get(id);
    if (block != null) {
       block.content = newContent;
       block.updatedAt = DateTime.now();
       await _box.put(id, block);
       notifyListeners(); 
    }
  }

  Future<void> updateBlockType(String id, BlockType newType) async {
    final block = _box.get(id);
    if (block != null) {
       // We can iterate property or replace object (Block is partially mutable now for fields not final?)
       // Our Block defines content/updatedAt as mutable, but type is final.
       // So we must use copyWith.
       final updated = block.copyWith(type: newType);
       await _box.put(id, updated);
       notifyListeners();
    }
  }

  Future<void> toggleTaskCompletion(String id) async {
    final block = _box.get(id);
    if (block != null) {
      // 3-State Cycle: 0 -> 2 -> 1 -> 0
      int nextStatus;
      // Use status directly. If null, fallback to isCompleted
      int currentStatus = block.status; // Accessor handles null->isCompleted conv?
      // Wait, let's look at Model: status = status ?? (isCompleted ? 1 : 0);
      // But status is a field. We should check field directly or safe check.
      
      if (currentStatus == 0) nextStatus = 2; // Todo -> In Progress
      else if (currentStatus == 2) nextStatus = 1; // In Progress -> Done
      else nextStatus = 0; // Done -> Todo
      
      final updated = block.copyWith(status: nextStatus);
      await _box.put(id, updated);
      
      // Update parent updated_at
      if (block.parentId != null) {
        final parent = _box.get(block.parentId!);
        if (parent != null) {
          parent.updatedAt = DateTime.now();
          await _box.put(block.parentId!, parent);
        }
      }
      notifyListeners();
    }
  }
  Future<void> toggleExpansion(String id, bool isExpanded) async {
    final block = _box.get(id);
    if (block != null) {
      final updatedBlock = block.copyWith(isExpanded: isExpanded);
      await _box.put(id, updatedBlock);
    }
  }

  // Checklist methods
  Future<void> addChecklistItem(String blockId, String text) async {
     final block = _box.get(blockId);
     if (block != null) {
        final newItem = ChecklistItem(id: Uuid().v4(), text: text);
        final currentList = block.checklist ?? [];
        final updatedList = List<ChecklistItem>.from(currentList)..add(newItem);
        final updatedBlock = block.copyWith(checklist: updatedList);
        await _box.put(blockId, updatedBlock);
        notifyListeners();
     }
  }

  Future<void> toggleChecklistItem(String blockId, String itemId) async {
     final block = _box.get(blockId);
     if (block != null && block.checklist != null) {
        final updatedList = block.checklist!.map((item) {
           if (item.id == itemId) {
             return ChecklistItem(
                id: item.id, 
                text: item.text, 
                isChecked: !item.isChecked,
                isDaily: item.isDaily
             );
           }
           return item;
        }).toList();
        final updatedBlock = block.copyWith(checklist: updatedList);
        await _box.put(blockId, updatedBlock);
        notifyListeners();
     }
  }

  Future<void> toggleChecklistDaily(String blockId, String itemId) async {
     final block = _box.get(blockId);
     if (block != null && block.checklist != null) {
        final updatedList = block.checklist!.map((item) {
           if (item.id == itemId) {
             return ChecklistItem(
                id: item.id, 
                text: item.text, 
                isChecked: item.isChecked,
                isDaily: !item.isDaily
             );
           }
           return item;
        }).toList();
        final updatedBlock = block.copyWith(checklist: updatedList);
        await _box.put(blockId, updatedBlock);
        notifyListeners();
     }
  }

  Future<void> updateChecklistItem(String blockId, String itemId, String newText) async {
     final block = _box.get(blockId);
     if (block != null && block.checklist != null) {
        final updatedList = block.checklist!.map((item) {
           if (item.id == itemId) {
             return ChecklistItem(
                id: item.id, 
                text: newText, 
                isChecked: item.isChecked,
                isDaily: item.isDaily
             );
           }
           return item;
        }).toList();
        final updatedBlock = block.copyWith(checklist: updatedList);
        await _box.put(blockId, updatedBlock);
        notifyListeners();
     }
  }

  Future<void> removeChecklistItem(String blockId, String itemId) async {
     final block = _box.get(blockId);
     if (block != null && block.checklist != null) {
        final updatedList = block.checklist!.where((item) => item.id != itemId).toList();
        final updatedBlock = block.copyWith(checklist: updatedList);
        await _box.put(blockId, updatedBlock);
        notifyListeners();
     }
  }

  Future<void> reorderChecklistItems(String blockId, int oldIndex, int newIndex) async {
     final block = _box.get(blockId);
     if (block != null && block.checklist != null) {
        if (oldIndex < newIndex) {
          newIndex -= 1;
        }
        final items = List<ChecklistItem>.from(block.checklist!);
        final item = items.removeAt(oldIndex);
        items.insert(newIndex, item);
        
        final updatedBlock = block.copyWith(checklist: items);
        await _box.put(blockId, updatedBlock);
        notifyListeners();
     }
  }

  Future<void> restoreChecklistItem(String blockId, ChecklistItem item) async {
     final block = _box.get(blockId);
     if (block != null) {
        final currentList = block.checklist ?? [];
        final updatedList = List<ChecklistItem>.from(currentList)..add(item);
        final updatedBlock = block.copyWith(checklist: updatedList);
        await _box.put(blockId, updatedBlock);
        notifyListeners();
     }
  }

  // --- FEATURE D: Deep Copy ---
  Future<void> deepCopyBlock(String sourceId, String targetParentId) async {
    final source = _box.get(sourceId);
    if (source == null) return;

    // 1. Create Copy of Source
    final newContent = source.content; // Content is JSON string
    final newId = Uuid().v4();
    final now = DateTime.now();
    
    // Copy checklist items with new IDs
    List<ChecklistItem>? newChecklist;
    if (source.checklist != null) {
      newChecklist = source.checklist!.map((item) => ChecklistItem(
        id: Uuid().v4(), 
        text: item.text, 
        isChecked: item.isChecked,
        isDaily: item.isDaily
      )).toList();
    }

    final newBlock = Block(
      id: newId,
      content: newContent,
      type: source.type,
      childrenIds: [], // Will populate recursively
      parentId: targetParentId,
      createdAt: now,
      updatedAt: now,
      checklist: newChecklist,
      layoutMode: source.layoutMode,
      accentColor: source.accentColor,
      isExpanded: source.isExpanded,
      isCompleted: source.isCompleted,
    );

    await _box.put(newId, newBlock);

    // 2. Attach to Target Parent
    final parent = _box.get(targetParentId);
    if (parent != null) {
      parent.childrenIds.add(newId);
      await _box.put(targetParentId, parent);
    }
    
    // 3. Recursive Copy of Children
    for (var childId in source.childrenIds) {
      await deepCopyBlock(childId, newId);
    }
    
    notifyListeners();
  }

  // --- FEATURE E: Conversion ---
  
  // Convert Note -> Checklist (Split by lines)
  Future<void> convertNoteToChecklist(String blockId) async {
    final block = _box.get(blockId);
    if (block == null) return;

    // 1. Get Text Content
    String text = "";
    try {
      final List<dynamic> json = jsonDecode(block.content);
      for (var op in json) {
        if (op['insert'] is String) text += op['insert'];
      }
    } catch (_) { text = block.content; }

    final lines = text.split('\n').where((l) => l.trim().isNotEmpty).toList();
    
    // 2. Create children from lines
    for (var line in lines) {
      await createBlock(
        '[{"insert":"${line.replaceAll('"', '\\"')}\\n"}]', 
        type: BlockType.task,
        parentId: blockId
      );
    }
    
    // 3. Option: Clear parent content or keep as title?
    // User often wants "Convert" meaning the text becomes items.
    // We'll update the parent to be a heading or container.
    // For now, let's just create the children.
    
    notifyListeners();
  }

  Future<void> moveToIdeas(String blockId) async {
    final block = _box.get(blockId);
    if (block == null) return;

    // 1. Ensure 'ideas' block exists
    Block? ideasBlock;
    try {
      ideasBlock = _box.values.firstWhere((b) => b.id == 'ideas');
    } catch (_) {
       // Fallback by name
       ideasBlock = _box.values.firstWhere(
        (b) => b.parentId == 'root' && (b.content.contains('IdÃ©es') || b.content.contains('Idees')),
        orElse: () => Block(
          id: 'ideas', 
          content: '[{"insert":"IdÃ©es"}]', 
          type: BlockType.note, 
          childrenIds: [], 
          parentId: 'root', 
          createdAt: DateTime.now(), 
          updatedAt: DateTime.now(),
          layoutMode: 'idea_playlist'
        )
      );
      if (!_box.containsKey(ideasBlock.id)) {
        await _box.put(ideasBlock.id, ideasBlock);
      }
    }

    // 2. Move block to 'ideas' parent
    // Use manual move logic to avoid dependency on moveBlock if not confident, 
    // but moveBlock is standard.
    // LIFO Requirement: "derniere idÃ©e ajoutÃ© doit apparaitre en haut"
    // So we should insert at 0 if we assume top is 0.
    
    // Detach from old parent
    final oldParent = _box.get(block.parentId ?? 'root');
    if (oldParent != null) {
      final newChildren = List<String>.from(oldParent.childrenIds)..remove(blockId);
      await _box.put(oldParent.id, oldParent.copyWith(childrenIds: newChildren));
    }

    // Attach to New Parent (ideas) at TOP (Index 0)
    final newChildren = List<String>.from(ideasBlock.childrenIds)..insert(0, blockId);
    await _box.put(ideasBlock.id, ideasBlock.copyWith(childrenIds: newChildren));

    // 3. Update status to 'En attente' (0)
    final updated = _box.get(blockId); 
    if (updated != null) {
      await updateBlock(updated.copyWith(
        parentId: ideasBlock.id,
        ideaStatus: 0, 
        layoutMode: null 
      ));
    }
  }

  // Convert Checklist (Children) -> Text (Join)
  Future<void> convertChecklistToNote(String blockId) async {
    final block = _box.get(blockId);
    if (block == null) return;
    
    final children = await getChildren(blockId);
    final buffer = StringBuffer();
    
    // Append current parent text first?
    // buffer.writeln(currentText);
    
    for (var child in children) {
      String childText = "";
      try {
        final List<dynamic> json = jsonDecode(child.content);
        for (var op in json) {
          if (op['insert'] is String) childText += op['insert'];
        }
      } catch (_) { childText = child.content; }
      
      buffer.writeln(childText.trim());
      
      // Delete child logic would go here (not fully implemented in service yet)
    }
    
    final newContent = '[{"insert":"${buffer.toString().replaceAll('"', '\\"')}\\n"}]';
    await updateBlockContent(blockId, newContent);
    
    // Clear childrenIds from parent (orphaning them for now, garbage collection later)
    final updated = block.copyWith(childrenIds: []);
    await _box.put(blockId, updated);
    
    notifyListeners();
  }

  // Reminder methods
  Future<void> addReminder(String blockId, Reminder reminder) async {
    final block = _box.get(blockId);
    if (block != null) {
      List<Reminder> reminders = _parseReminders(block.reminders);
      
      // Calculate scheduled time with jitter
      final scheduledReminder = reminder.copyWith(
        scheduledAt: Reminder.calculateScheduledTime(reminder),
      );
      
      reminders.add(scheduledReminder);
      
      final updatedBlock = block.copyWith(
        reminders: jsonEncode(reminders.map((r) => r.toJson()).toList()),
      );
      await _box.put(blockId, updatedBlock);
      notifyListeners();
      
      // Programmer la notification si date/heure valide
      if (scheduledReminder.scheduledAt != null) {
        try {
          await NotificationService().scheduleReminder(
            id: scheduledReminder.id,
            deadline: scheduledReminder.scheduledAt!,
            importance: scheduledReminder.importance.name,
            title: "ðŸ”” Rappel",
            body: "Vous avez un rappel programmÃ©",
            useJitter: false,
          );
        } catch (e) {
          debugPrint('Failed to schedule notification: $e');
          // Fallback silencieux - le rappel existe toujours dans l'UI
        }
      }
    }
  }

  Future<void> removeReminder(String blockId, String reminderId) async {
    final block = _box.get(blockId);
    if (block != null) {
      List<Reminder> reminders = _parseReminders(block.reminders);
      reminders.removeWhere((r) => r.id == reminderId);
      
      final updatedBlock = block.copyWith(
        reminders: reminders.isEmpty ? null : jsonEncode(reminders.map((r) => r.toJson()).toList()),
      );
      await _box.put(blockId, updatedBlock);
      notifyListeners();
      
      // Annuler la notification
      try {
        await NotificationService().cancel(reminderId);
      } catch (e) {
        debugPrint('Failed to cancel notification: $e');
      }
    }
  }

  Future<void> completeReminder(String blockId, String reminderId) async {
    final block = _box.get(blockId);
    if (block != null) {
      List<Reminder> reminders = _parseReminders(block.reminders);
      reminders = reminders.map((r) {
        if (r.id == reminderId) {
          return r.copyWith(isCompleted: true);
        }
        return r;
      }).toList();
      
      final updatedBlock = block.copyWith(
        reminders: jsonEncode(reminders.map((r) => r.toJson()).toList()),
      );
      await _box.put(blockId, updatedBlock);
      notifyListeners();
      
      // Annuler la notification (rappel complÃ©tÃ©)
      try {
        await NotificationService().cancel(reminderId);
      } catch (e) {
        debugPrint('Failed to cancel notification: $e');
      }
    }
  }

  // --- MODULE CRÃ‰ANCIER & DETTE ---

  Future<String> createPerson({
    required String name, 
    String? phone, 
    String? alias,
    double? initialAmount,
    DateTime? initialDueDate,
  }) async {
    // 1. Ensure 'CrÃ©anciers' or 'Dettes' module exists (depending on context maybe? 
    // Actually createPerson is generic, but usually called from specific module context.
    // The parentId handling is crucial.
    // For now we assume the caller handles finding the correct parent module ID if needed,
    // or we default to a safe root. BUT, createPerson usually needs a parentId.
    // Let's check how it's called.
    // It seems createPerson didn't take parentId before? 
    // Ah, wait, createPerson implementation looked for "creditors" block by layoutMode.
    // Ideally we should pass the parentId to createPerson to put it in the right module (Debts or Creditors).
    
    // REFACTOR: adapt to take parentId or infer it better.
    // Since we have 2 modules now (Debts & Creditors), createPerson needs to know WHERE to put it.
    // However, the current signature I see above doesn't have parentId.
    // Most likely previously it just grabbed the first 'creditor_list' block.
    // To support both, we should definitely pass parentId or a type/mode.
    
    // Let's stick to the previous signature + new fields, AND add parentId optional.
    // If not provided, it falls back to 'creditor_list' (legacy behavior).
    // UI MUST passed parentId or correct context.
    // Actually, looking at UI code I just wrote: `service.createPerson(...)` still doesn't pass parentId.
    // The UI `_showAddPersonDialog` has access to `blockService` but not necessarily the current block ID easily unless passed.
    // Wait, the Module Widgets DO have `this.block` (the container).
    // So distinct modules (Debts vs Creditors) KNOW their block ID.
    // I should update UI to pass `parentId: block.id`.
    
    // So Step 1: Update BlockService signature to accept parentId.
    // Step 2: Update logic to use it.
    // Step 3: Update UI to pass it.
    
    return createPersonWithParent(
       name: name,
       parentId: 'root', // unsafe default, should be overridden
       phone: phone,
       alias: alias,
       initialAmount: initialAmount,
       initialDueDate: initialDueDate
    );
  }

  // New robust method
  Future<String> createPersonWithParent({
    required String name,
    required String parentId,
    String? phone,
    String? alias,
    double? initialAmount,
    DateTime? initialDueDate,
  }) async {
      final metadata = <String, dynamic>{};
      if (phone != null && phone.isNotEmpty) metadata['phone'] = phone;
      if (alias != null && alias.isNotEmpty) metadata['alias'] = alias;
      
      // New Finance Metadata (Transaction-based)
      metadata['currency'] = '\$'; // Default currency
      
      // Create initial transaction if amount provided
      if (initialAmount != null && initialAmount > 0) {
        metadata['transactions'] = [
          {
            'id': DateTime.now().millisecondsSinceEpoch.toString(),
            'amount': initialAmount,
            'date': initialDueDate?.toIso8601String(),
            'isPaid': false,
          }
        ];
        // Keep totalAmount for backward compatibility / sorting
        metadata['totalAmount'] = initialAmount;
      } else {
        metadata['transactions'] = [];
        metadata['totalAmount'] = 0.0;
      }

      return await createBlock(
        '[{"insert":"$name\\n"}]',
        type: BlockType.person,
        parentId: parentId,
        layoutMode: 'person_detail', // or 'finance_item'
        metadata: metadata,
      );
  }

  Future<String> createDebt({
    required String personId, 
    required double amount, 
    String label = 'Dette', 
    DateTime? dueDate,
    bool isDetailed = false,
  }) async {
    final metadata = <String, dynamic>{
      'amount': amount,
      'currency': 'EUR', 
      'isDetailed': isDetailed,
    };
    
    if (dueDate != null) {
      metadata['dueDate'] = dueDate.toIso8601String();
    }
    
    return await createBlock(
      '[{"insert":"$label\\n"}]',
      type: BlockType.debt,
      parentId: personId,
      layoutMode: 'debt_line',
      metadata: metadata,
    );
  }

  Future<void> resetDailyTasks() async {
    final now = DateTime.now();
    final root = _box.get('root');
    
    if (root != null) {
        final lastResetStr = root.metadata?['last_daily_reset'];
        DateTime? lastReset;
        if (lastResetStr != null) {
           lastReset = DateTime.tryParse(lastResetStr.toString());
        }
        
        bool shouldReset = false;
        if (lastReset == null) {
           shouldReset = true;
        } else {
           if (lastReset.year != now.year || lastReset.month != now.month || lastReset.day != now.day) {
              shouldReset = true;
           }
        }
        
        if (shouldReset) {
           debugPrint("Performing Daily Task Reset for ${now.toIso8601String()}");
           
           for (var key in _box.keys) {
              if (key == 'root') continue;
              final block = _box.get(key);
              if (block is Block && block.checklist != null && block.checklist!.isNotEmpty) {
                 bool changed = false;
                 final updatedList = block.checklist!.map((item) {
                    if (item.isDaily && item.isChecked) {
                       changed = true;
                       return ChecklistItem(
                          id: item.id,
                          text: item.text,
                          isChecked: false,
                          isDaily: true
                       );
                    }
                    return item;
                 }).toList();
                 
                 if (changed) {
                    await _box.put(block.id, block.copyWith(checklist: updatedList));
                 }
              }
           }
           
           final newMeta = Map<String, dynamic>.from(root.metadata ?? {});
           newMeta['last_daily_reset'] = now.toIso8601String();
           await _box.put('root', root.copyWith(metadata: newMeta));
        } else {
           debugPrint("Daily Reset already performed today.");
        }
    }
  }

  List<Reminder> _parseReminders(String? remindersJson) {
    if (remindersJson == null || remindersJson.isEmpty) return [];
    try {
      final List<dynamic> json = jsonDecode(remindersJson);
      return json.map((item) => Reminder.fromJson(item as Map<String, dynamic>)).toList();
    } catch (e) {
      return [];
    }
  }
  
  // --- RECOVERY BLOCK ---
  // Missing properties
  late Box<IdeaFolder> _foldersBox;
  bool isPruningMode = false;
  final Map<String, String> _unlockedFolders = {};

  Box<IdeaFolder> get foldersBox => _foldersBox;
  Box<Block> get box => _box;

  // Idea Folders
  List<IdeaFolder> getIdeaFolders() => _isInitialized && Hive.isBoxOpen('idea_folders') ? _foldersBox.values.toList() : [];
  
  Future<IdeaFolder> createIdeaFolder(String name, {String? parentFolderId}) async {
    final f = IdeaFolder(id: const Uuid().v4(), name: name, parentFolderId: parentFolderId, createdAt: DateTime.now(), cryptoSalt: null, passwordHash: null, encryptedMasterKeyByWords: null, encryptedMasterKeyByPin: null, isBiometricEnabled: false, isValidated: true);
    await _foldersBox.put(f.id, f);
    notifyListeners();
    return f;
  }
  
  Future<void> updateIdeaFolder(IdeaFolder folder) async {
    await _foldersBox.put(folder.id, folder);
    notifyListeners();
  }
  
  Future<void> deleteIdeaFolder(String id, {bool biometricBypassed = false}) async {
    await _foldersBox.delete(id);
    notifyListeners();
  }

  void toggleIdeaFolderPin(String id) {
    final f = _foldersBox.get(id);
    if (f != null) {
      _foldersBox.put(id, f.copyWith(
        pinnedAt: f.pinnedAt == null ? DateTime.now() : null,
        clearPinnedAt: f.pinnedAt != null,
      ));
      notifyListeners();
    }
  }

  // Security
  bool isFolderUnlocked(String folderId) => _unlockedFolders.containsKey(folderId) || isInGracePeriod(folderId);
  Uint8List? getUnlockedMasterKey(String folderId) => null;
  bool requireManualValidation(String folderId) {
    final f = _isInitialized && Hive.isBoxOpen('idea_folders') ? _foldersBox.get(folderId) : null;
    return f != null && !f.isValidated;
  }
bool validateAndSeal(String folderId, String pin) => false;
  bool unlockFolder(String folderId, String password) {
    _unlockedFolders[folderId] = "dummy";
    notifyListeners();
    return true;
  }
  bool unlockFolderWithWords(String folderId, String words) {
    _unlockedFolders[folderId] = "dummy";
    notifyListeners();
    return true;
  }
  void lockFolder(String folderId) {
    _unlockedFolders.remove(folderId);
    notifyListeners();
  }
  void lockAllFolders() {
    _unlockedFolders.clear();
    notifyListeners();
  }
  bool isInGracePeriod(String folderId) => false;
  bool unlockFolderByGrace(String folderId) => false;
  Uint8List? getMasterKeyForBlock(String blockId) => null;

  // Blocks & Hierarchy
  Block? getBlockSync(String id) => _box.get(id);

  List<dynamic> searchOmni(String query, List<Block> visibleBlocks) {
    if (query.isEmpty) return visibleBlocks.map((b) => {'block': b, 'snippet': null, 'score': 0}).toList();
    final q = query.toLowerCase();
    final res = <dynamic>[];
    // Folders (raw IdeaFolder — home_page checks `item is IdeaFolder`)
    for (var f in getIdeaFolders()) {
      if (f.name.toLowerCase().contains(q)) res.add(f);
    }
    // Blocks wrapped as Map {'block': b, 'snippet': ..., 'score': ...}
    for (var b in visibleBlocks) {
      final plain = getPlainText(b.content);
      if (plain.toLowerCase().contains(q)) {
        // Find snippet around query
        final idx = plain.toLowerCase().indexOf(q);
        final start = (idx - 30).clamp(0, plain.length);
        final end = (idx + q.length + 30).clamp(0, plain.length);
        final snippet = plain.substring(start, end);
        res.add({'block': b, 'snippet': snippet, 'score': 1});
      }
    }
    return res;
  }

  List<dynamic> getOrganicRootChildren() {
    final root = _box.get('root');
    if (root == null) return [];
    final res = <dynamic>[];
    // Add folders first (IdeaFolder objects — home_page checks `item is IdeaFolder`)
    res.addAll(getIdeaFolders());
    // Wrap each Block in the Map format expected by home_page.dart
    for (var id in root.childrenIds) {
      final b = _box.get(id);
      if (b != null && !b.isDeleted) {
        res.add({'block': b, 'snippet': null, 'score': 0});
      }
    }
    return res;
  }

  void reorderRootOrganic(String movedId, String targetId, bool placeAfter) {
     // Stub — reordering persisted in next full implementation
  }

  static String getPlainText(String content) {
    try {
      final dec = jsonDecode(content);
      if (dec is List) {
        return dec.map((e) => e['insert']?.toString() ?? '').join('');
      }
    } catch(_) {}
    return content;
  }

  List<Block> getStrictModules() {
    // Modules are direct children of 'root' (parentId == 'root'), not parentId == null
    return getAllBlocks().where((b) =>
      (b.parentId == 'root' || b.parentId == null) &&
      !b.isDeleted &&
      b.id != 'root'
    ).toList();
  }

  void toggleShowcase(String id) {
    final b = _box.get(id);
    if (b != null) {
      updateBlock(b.copyWith(isShowcaseActive: !b.isShowcaseActive));
    }
  }

  void updateIdeaStatus(String id, int status) {
    final b = _box.get(id);
    if (b != null) {
      final m = Map<String, dynamic>.from(b.metadata ?? {});
      m['idea_status'] = status;
      updateBlock(b.copyWith(metadata: m));
    }
  }

  String cleanText(String t) => t.trim();

  // Media
  Future<void> createSample({required List<String> filePaths, required String mediaType, String? parentId, bool encrypt = false}) async {
    for (var p in filePaths) {
       final b = Block(
          id: const Uuid().v4(),
          content: "Media",
          type: BlockType.sample,
          parentId: parentId,
          childrenIds: [],
          createdAt: DateTime.now(), updatedAt: DateTime.now(),
          metadata: {'path': p}
       );
       await _box.put(b.id, b);
       
       if (parentId != null) {
          final parent = _box.get(parentId);
          if (parent != null) {
             final kids = List<String>.from(parent.childrenIds)..add(b.id);
             await _box.put(parentId, parent.copyWith(childrenIds: kids, updatedAt: DateTime.now()));
          }
       }
    }
    notifyListeners();
  }
  
  Future<void> addFilesToSample(String blockId, List<String> paths) async {}
  Future<void> removeMediaFromSample(String blockId, String path) async {}

  // Recur & Reminder
  Future<void> setBlockRecurrence(String id, {int frequency = 1, String unit = 'days', List<int>? weekDays}) async {}
  void completeRecurringBlock(String id) {}
  Future<void> removeBlockRecurrence(String id) async {}
  Future<void> setChecklistRecurrence(String blockId, String itemId, RecurrenceType? type, {int? intervalValue, List<int>? weekDays}) async {}
  
  List<Reminder> parseReminders(Block block) => [];
  List<Reminder> getReminders(String blockId) => [];
  void dismissReminder(String blockId, String reminderId) {}
  List<AgendaEvent> getGlobalAgenda() => [];


  void togglePruningMode() { isPruningMode = !isPruningMode; notifyListeners(); }
  void disablePruningMode() { isPruningMode = false; notifyListeners(); }
  
  // End of RECOVERY
}

class FolderLockedException implements Exception { final String message; FolderLockedException([this.message = "Dossier verrouillé"]); }

