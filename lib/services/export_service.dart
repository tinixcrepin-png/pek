import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import '../models/block_model.dart';
import 'block_service.dart';
import 'package:share_plus/share_plus.dart';

class ExportService {
  final BlockService _blockService;

  ExportService(this._blockService);

  /// Export an idea (ordinary space) to .whtt file
  Future<String?> exportIdeaToWhtt(String blockId) async {
    try {
      final block = await _blockService.getBlock(blockId);
      if (block == null) return null;

      // Build JSON
      final whttData = await _buildWhttStructure(block);
      final jsonString = JsonEncoder.withIndent('  ').convert(whttData);

      // Filename
      final title = _getPlainText(block.content);
      final safeTitle = title.replaceAll(RegExp(r'[^\w\s-]'), '').replaceAll(' ', '_');
      final dateStr = DateFormat('yyyyMMdd').format(DateTime.now());
      final filename = '${safeTitle}_$dateStr.whtt';

      // Save to Temp directory
      final tempDir = await getTemporaryDirectory();
      final filePath = '${tempDir.path}/$filename';
      final file = File(filePath);
      await file.writeAsString(jsonString);

      // Share/Save Dialog
      final result = await Share.shareXFiles(
        [XFile(filePath)],
        subject: 'Export Idée: $title',
        text: 'Sauvegarde de l\'idée "$title" au format .whtt',
      );

      return (result.status == ShareResultStatus.success) ? filePath : null;

    } catch (e, stack) {
      debugPrint('[ExportService] Export error: $e\n$stack');
      return null;
    }
  }

  /// Build .whtt JSON structure
  Future<Map<String, dynamic>> _buildWhttStructure(Block rootBlock) async {
    return {
      'formatVersion': 1,
      'exportDate': DateTime.now().toIso8601String(),
      'metadata': {
        'title': _getPlainText(rootBlock.content),
        'type': 'idea',
        'createdAt': rootBlock.createdAt.toIso8601String(),
      },
      'rootBlock': await _serializeBlock(rootBlock),
    };
  }

  /// Recursively serialize a block and its children
  Future<Map<String, dynamic>> _serializeBlock(Block block) async {
    final children = <Map<String, dynamic>>[];
    
    // Get children in order
    for (final childId in block.childrenIds) {
      final child = await _blockService.getBlock(childId);
      if (child != null) {
        children.add(await _serializeBlock(child));
      }
    }

    return {
      'id': block.id, // Keep original ID for reference
      'content': block.content,
      'type': block.type.toString().split('.').last,
      'createdAt': block.createdAt.toIso8601String(),
      'updatedAt': block.updatedAt.toIso8601String(),
      'isExpanded': block.isExpanded,
      'layoutMode': block.layoutMode,
      'accentColor': block.accentColor,
      'status': block.status,
      'checklist': block.checklist?.map((item) => {
        'id': item.id,
        'text': item.text,
        'isChecked': item.isChecked,
      }).toList() as List<Map<String, dynamic>>?,
      'children': children,
    };
  }

  /// Import an idea from .whtt file
  Future<String?> importIdeaFromWhtt() async {
    try {
      // Pick file (FileType.any to avoid Android extension issues)
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any, 
      );

      if (result == null || result.files.isEmpty) return null;

      final filePath = result.files.single.path;
      if (filePath == null) return null;

      // Manual extension validation
      if (!filePath.toLowerCase().endsWith('.whtt') && 
          !result.files.single.name.toLowerCase().endsWith('.whtt')) {
          // Optional: throw warning or just try to parse anyway if it's JSON
          // For now, let's try to parse it. If it fails, JSON decode will throw.
      }

      // Read and parse JSON
      final file = File(filePath);
      final jsonString = await file.readAsString();
      final whttData = jsonDecode(jsonString) as Map<String, dynamic>;

      // Validate format version
      final formatVersion = whttData['formatVersion'] as int?;
      if (formatVersion != 1) {
        throw 'Version incompatible (attendu: 1, reçu: $formatVersion)';
      }

      // Deserialize and create blocks
      final rootBlockData = whttData['rootBlock'] as Map<String, dynamic>;
      
      // Check for duplicates and modify title if needed
      var content = rootBlockData['content'] as String;
      final originalTitle = _getPlainText(content);
      
      final existingBlocks = _blockService.rootBlocks;
      final isDuplicate = existingBlocks.any((b) => _getPlainText(b.content) == originalTitle);
      
      if (isDuplicate) {
        final dateFormat = DateFormat('dd/MM HH:mm');
        final suffix = " (Import ${dateFormat.format(DateTime.now())})";
        // If content is JSON (Quill), we need to inject the suffix into the JSON
        // For simplicity, we'll just append it if possible, or recreate basic JSON
        // Find next numeric suffix
        int count = 1;
        String newTitle = "$originalTitle ($count)";
        
        while (existingBlocks.any((b) => _getPlainText(b.content) == newTitle)) {
          count++;
          newTitle = "$originalTitle ($count)";
        }
        
        try {
            rootBlockData['content'] = jsonEncode([
              {'insert': '$newTitle\n'}
            ]);
        } catch (e) {
            rootBlockData['content'] = content; 
        }
      }

      final newRootId = await _deserializeBlock(rootBlockData, 'root');
      
      // CRITICAL FIX: Link the new root block to the logical ROOT of the app
      await _blockService.addChildToRoot(newRootId);

      debugPrint('[ExportService] Imported successfully: $newRootId');
      return newRootId;
    } catch (e, stack) {
      debugPrint('[ExportService] Import error: $e\n$stack');
      rethrow; // Let UI handle error display
    }
  }

  /// Recursively deserialize a block with new IDs
  Future<String> _deserializeBlock(Map<String, dynamic> json, String parentId) async {
    // Parse block type
    final typeStr = json['type'] as String;
    final type = BlockType.values.firstWhere(
      (t) => t.toString().split('.').last == typeStr,
      orElse: () => BlockType.note,
    );

    // Parse checklist
    List<ChecklistItem>? checklist;
    if (json['checklist'] != null) {
      checklist = (json['checklist'] as List).map((item) {
        return ChecklistItem(
          id: item['id'] as String,
          text: item['text'] as String,
          isChecked: item['isChecked'] as bool? ?? false,
        );
      }).toList();
    }

    // Create block with new ID
    final newBlock = Block(
      id: _blockService.generateId(),
      content: json['content'] as String,
      type: type,
      childrenIds: [], // Will be populated after children are created
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      parentId: parentId,
      isExpanded: json['isExpanded'] as bool? ?? false,
      checklist: checklist,
      layoutMode: json['layoutMode'] as String?,
      accentColor: json['accentColor'] as int?,
      status: json['status'] as int? ?? 0,
    );

    // Save block
    await _blockService.saveBlock(newBlock);

    // Process children recursively
    final childrenData = json['children'] as List? ?? [];
    final childIds = <String>[];
    
    for (final childData in childrenData) {
      final childId = await _deserializeBlock(
        childData as Map<String, dynamic>,
        newBlock.id,
      );
      childIds.add(childId);
    }

    // Update block with children IDs
    if (childIds.isNotEmpty) {
      final updatedBlock = newBlock.copyWith(childrenIds: childIds);
      await _blockService.saveBlock(updatedBlock);
    }

    return newBlock.id;
  }

  /// --- FULL BACKUP (SNAPSHOT) ---

  Future<String?> exportFullSnapshot() async {
    try {
      final allBlocks = _blockService.getAllBlocks();
      
      // Serialize all blocks using the flat serializer
      final List<Map<String, dynamic>> serializedBlocks = [];
      for (var block in allBlocks) {
        serializedBlocks.add(_serializeBlockFlat(block));
      }

      final snapshotData = {
        'formatVersion': 2,
        'type': 'full_snapshot',
        'exportDate': DateTime.now().toIso8601String(),
        'blocks': serializedBlocks,
      };

      final jsonString = JsonEncoder.withIndent('  ').convert(snapshotData);
      
      // Filename with .wntt extension (Whole Neon Thought Tree)
      final dateStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final filename = 'neon_backup_$dateStr.wntt';

      // Save to Temp directory (EXACTLY like exportIdeaToWhtt)
      final tempDir = await getTemporaryDirectory();
      final filePath = '${tempDir.path}/$filename';
      final file = File(filePath);
      await file.writeAsString(jsonString);

      // Share/Save Dialog (EXACTLY like exportIdeaToWhtt)
      final result = await Share.shareXFiles(
        [XFile(filePath)],
        subject: 'Sauvegarde Neon Complète',
        text: 'Sauvegarde complète de votre cerveau Neon au format .wntt',
      );

      return (result.status == ShareResultStatus.success) ? filePath : null;

    } catch (e, stack) {
      debugPrint('[ExportService] Backup error: $e\n$stack');
      return null;
    }
  }

  Future<bool> importFullSnapshot(BuildContext context) async {
    try {
      // 1. Pick File (withData: true important for Web)
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true, 
      );
      if (result == null || result.files.isEmpty) return false;
      
      // Validate extension (should be .wntt for full backup)
      final fileName = result.files.single.name;
      if (!fileName.toLowerCase().endsWith('.wntt')) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Format invalide. Veuillez sélectionner un fichier .wntt"),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return false;
      }
      
      String jsonString;
      
      // 2. Read Content (Cross-platform)
      if (kIsWeb) {
        // Web: Read from bytes
        final bytes = result.files.single.bytes;
        if (bytes == null) throw "Impossible de lire le fichier (bytes null)";
        jsonString = utf8.decode(bytes);
      } else {
        // Mobile/Desktop: Read from path
        final filePath = result.files.single.path;
        if (filePath == null) return false;
        final file = File(filePath);
        jsonString = await file.readAsString();
      }

      final data = jsonDecode(jsonString) as Map<String, dynamic>;

      // 3. Validate format
      if (data['type'] != 'full_snapshot') {
        throw 'Ce fichier n\'est pas une sauvegarde complète valide.';
      }
      
      if ((data['formatVersion'] as int? ?? 0) < 2) {
        throw 'Version de sauvegarde incompatible. Veuillez créer une nouvelle sauvegarde.';
      }

      // 4. RESTORE PROCESS
      debugPrint("[ExportService] Starting full restore from .wntt...");
      await _blockService.clearAllBlocks();
      
      final blocksList = data['blocks'] as List;
      debugPrint("[ExportService] Restoring ${blocksList.length} blocks...");
      
      for (var blockData in blocksList) {
        await _restoreBlock(blockData as Map<String, dynamic>);
      }
      
      debugPrint("[ExportService] Restore complete. Refreshing UI...");
      _blockService.notifyListeners(); // Force refresh UI
      
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("✅ Sauvegarde restaurée avec succès !"),
            backgroundColor: Colors.green,
          ),
        );
      }
      
      return true;

    } catch (e, stack) {
      debugPrint('[ExportService] Restore error: $e\n$stack');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("❌ Erreur de restauration: $e"),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
      return false;
    }
  }

  Future<void> _restoreBlock(Map<String, dynamic> json) async {
      try {
        final typeStr = json['type'] as String;
        final type = BlockType.values.firstWhere(
          (t) => t.toString().split('.').last == typeStr,
          orElse: () => BlockType.note,
        );

        // Checklist
        List<ChecklistItem>? checklist;
        if (json['checklist'] != null) {
          checklist = (json['checklist'] as List).map((item) {
            return ChecklistItem(
              id: item['id'] as String,
              text: item['text'] as String,
              isChecked: item['isChecked'] as bool? ?? false,
            );
          }).toList();
        }

        // Create Block manually with EXACT ID
        final block = Block(
          id: json['id'] as String,
          content: json['content'] as String,
          type: type,
          childrenIds: List<String>.from(json['childrenIds'] ?? []),
          createdAt: DateTime.parse(json['createdAt'] as String),
          updatedAt: DateTime.parse(json['updatedAt'] as String),
          parentId: json['parentId'],
          isExpanded: json['isExpanded'] as bool? ?? false,
          checklist: checklist,
          layoutMode: json['layoutMode'] as String?,
          accentColor: json['accentColor'] as int?,
          status: json['status'] as int? ?? 0,
          ideaStatus: json['ideaStatus'] as int? ?? 0,
          reminders: json['reminders'] as String?,
        );

        // Save directly to service (bypass creation logic to preserve IDs)
        // We need a direct 'put' method? saveBlock calls put.
        await _blockService.saveBlock(block);
        
      } catch (e) {
        debugPrint("Error restoring block ${json['id']}: $e");
      }
  }

  Map<String, dynamic> _serializeBlockFlat(Block block) {
       return {
      'id': block.id,
      'content': block.content,
      'type': block.type.toString().split('.').last,
      'childrenIds': block.childrenIds, // Just IDs
      'createdAt': block.createdAt.toIso8601String(),
      'updatedAt': block.updatedAt.toIso8601String(),
      'parentId': block.parentId, // Crucial
      'isExpanded': block.isExpanded,
      'layoutMode': block.layoutMode,
      'accentColor': block.accentColor,
      'status': block.status,
      'ideaStatus': block.ideaStatus,
      'checklist': block.checklist?.map((item) => {
        'id': item.id,
        'text': item.text,
        'isChecked': item.isChecked,
      }).toList(),
      'reminders': block.reminders, 
    };
  }

  String _getPlainText(String content) {
    if (content.isEmpty) return 'Sans titre';
    try {
      final List<dynamic> json = jsonDecode(content); // dynamic?
      // Simple extraction
      for (var op in json) {
        if (op['insert'] is String) return op['insert'].toString().trim().split('\n').first;
      }
      return 'Sans titre';
    } catch (e) {
      return content.isEmpty ? 'Sans titre' : content;
    }
  }
}
