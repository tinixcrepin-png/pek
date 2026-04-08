import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

part 'block_model.g.dart';

@HiveType(typeId: 1)
enum BlockType {
  @HiveField(0)
  note,
  @HiveField(1)
  task,
  @HiveField(2)
  heading,
  @HiveField(3)
  quote,
  @HiveField(4)
  person,
  @HiveField(5)
  debt,
  @HiveField(6)
  appointment,
  @HiveField(7)
  sample, // Échantillon (Image ou Audio)
}

@HiveType(typeId: 10)
enum RecurrenceType {
  @HiveField(0)
  daily,
  @HiveField(1)
  interval,
  @HiveField(2)
  weekly,
  @HiveField(3)
  monthly,
}

@HiveType(typeId: 2)
class ChecklistItem {
  @HiveField(0)
  String id;
  
  @HiveField(1)
  String text;
  
  @HiveField(2)
  bool isChecked;

  @HiveField(3, defaultValue: false)
  bool isDaily;

  @HiveField(4)
  RecurrenceType? recurrenceType;

  @HiveField(5)
  int? intervalValue;

  @HiveField(6)
  List<int>? weekDays;

  @HiveField(7)
  DateTime? nextOccurrence;

  ChecklistItem({
    required this.id, 
    required this.text, 
    this.isChecked = false,
    this.isDaily = false,
    this.recurrenceType,
    this.intervalValue,
    this.weekDays,
    this.nextOccurrence,
  });
}

@HiveType(typeId: 3)  // Changed from 0 to 3 to force new structure
class Block {
  @HiveField(0)
  final String id;
  
  @HiveField(1)
  String content;
  
  @HiveField(2)
  final BlockType type;
  
  @HiveField(3)
  List<String> childrenIds;
  
  @HiveField(4)
  final DateTime createdAt;
  
  @HiveField(5)
  DateTime updatedAt;
  

  @HiveField(7)
  String? parentId;
  
  @HiveField(8, defaultValue: false)
  bool isExpanded;

  @HiveField(9)
  List<ChecklistItem>? checklist;

  @HiveField(10)
  String? reminders; // JSON string of List<Reminder>

  @HiveField(11)
  String? layoutMode; // 'standard', 'checklist_focus'

  @HiveField(12)
  int? accentColor; // 0xFF...

  @HiveField(13, defaultValue: false)
  bool isDeleted;

  @HiveField(14)
  DateTime? deletedAt;

  @HiveField(15, defaultValue: 0)
  int status; // 0: Todo, 1: Done, 2: In Progress

  @HiveField(16, defaultValue: 0)
  int ideaStatus; // 0: En attente, 1: En cours, 2: En pause, 3: Terminée

  @HiveField(17, defaultValue: true)
  bool isActive; 

  @HiveField(18)
  Map<String, dynamic>? metadata;

  @HiveField(19, defaultValue: false)
  bool isShowcaseActive;

  @HiveField(20)
  DateTime? pinnedAt; // null = not pinned; DateTime = pinned at that moment (LIFO)

  @HiveField(21)
  String? folderId; // null = root; String = ID of IdeaFolder

  @HiveField(22, defaultValue: false)
  bool isEncrypted; // Indique si `content` est du JSON pur ou un Ciphertext Base64

  Block({
    required this.id,
    required this.content,
    required this.type,
    required this.childrenIds,
    required this.createdAt,
    required this.updatedAt,
    bool isCompleted = false,
    this.parentId,
    this.isExpanded = false,
    this.checklist,
    this.reminders,
    this.layoutMode = 'standard',
    this.accentColor,
    this.isDeleted = false,
    this.deletedAt,
    int? status,
    this.ideaStatus = 0,
    this.isActive = true,
    this.metadata,
    this.isShowcaseActive = false,
    this.pinnedAt,
    this.folderId,
    this.isEncrypted = false,
  }) : status = status ?? (isCompleted ? 1 : 0);

  // Backward compatibility
  bool get isCompleted => status == 1;
  set isCompleted(bool value) {
    status = value ? 1 : 0;
  }

        
  factory Block.create({
    String? content,
    BlockType type = BlockType.note,
    String? parentId,
    String layoutMode = 'standard',
    int? accentColor,
    int ideaStatus = 0,
    bool isActive = true,
    Map<String, dynamic>? metadata,
    bool isShowcaseActive = false,
  }) {
    final now = DateTime.now();
    return Block(
      id: const Uuid().v4(),
      content: content ?? '',
      type: type,
      childrenIds: [], 
      createdAt: now,
      updatedAt: now,
      isCompleted: false,
      parentId: parentId,
      isExpanded: false, // Default closed
      checklist: null,
      reminders: null,
      layoutMode: layoutMode,
      accentColor: accentColor,
      isDeleted: false,
      deletedAt: null,
      ideaStatus: ideaStatus,
      isActive: isActive,
      metadata: metadata,
      isShowcaseActive: isShowcaseActive,
      folderId: null, // by default new blocks go to root
      isEncrypted: false,
    );
  }

  Block copyWith({
    String? content,
    BlockType? type,
    List<String>? childrenIds,
    bool? isCompleted,
    DateTime? updatedAt,
    String? parentId,
    bool? isExpanded,
    List<ChecklistItem>? checklist,
    String? reminders,
    String? layoutMode,
    int? accentColor,
    bool? isDeleted,
    DateTime? deletedAt,
    int? status,
    int? ideaStatus,
    bool? isActive,
    Map<String, dynamic>? metadata,
    bool? isShowcaseActive,
    DateTime? pinnedAt,
    bool clearPin = false, // Pass clearPin: true to set pinnedAt to null
    String? folderId,
    bool clearFolder = false, // Pass clearFolder: true to moveToRoot
    bool? isEncrypted,
  }) {
    return Block(
      id: id,
      content: content ?? this.content,
      type: type ?? this.type,
      childrenIds: childrenIds ?? List.from(this.childrenIds),
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      isCompleted: isCompleted ?? this.isCompleted,
      parentId: parentId ?? this.parentId,
      isExpanded: isExpanded ?? this.isExpanded,
      checklist: checklist ?? (this.checklist != null ? List.from(this.checklist!) : null),
      reminders: reminders ?? this.reminders,
      layoutMode: layoutMode ?? this.layoutMode,
      accentColor: accentColor ?? this.accentColor,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      status: status ?? this.status,
      ideaStatus: ideaStatus ?? this.ideaStatus,
      isActive: isActive ?? this.isActive,
      metadata: metadata ?? (this.metadata != null ? Map.from(this.metadata!) : null),
      isShowcaseActive: isShowcaseActive ?? this.isShowcaseActive,
      pinnedAt: clearPin ? null : (pinnedAt ?? this.pinnedAt),
      folderId: clearFolder ? null : (folderId ?? this.folderId),
      isEncrypted: isEncrypted ?? this.isEncrypted,
    );
  }
}
