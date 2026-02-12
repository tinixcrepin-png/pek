// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'block_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class ChecklistItemAdapter extends TypeAdapter<ChecklistItem> {
  @override
  final int typeId = 2;

  @override
  ChecklistItem read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ChecklistItem(
      id: fields[0] as String,
      text: fields[1] as String,
      isChecked: fields[2] as bool,
      isDaily: fields[3] == null ? false : fields[3] as bool,
    );
  }

  @override
  void write(BinaryWriter writer, ChecklistItem obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.text)
      ..writeByte(2)
      ..write(obj.isChecked)
      ..writeByte(3)
      ..write(obj.isDaily);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChecklistItemAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class BlockAdapter extends TypeAdapter<Block> {
  @override
  final int typeId = 3;

  @override
  Block read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return Block(
      id: fields[0] as String,
      content: fields[1] as String,
      type: fields[2] as BlockType,
      childrenIds: (fields[3] as List).cast<String>(),
      createdAt: fields[4] as DateTime,
      updatedAt: fields[5] as DateTime,
      parentId: fields[7] as String?,
      isExpanded: fields[8] == null ? false : fields[8] as bool,
      checklist: (fields[9] as List?)?.cast<ChecklistItem>(),
      reminders: fields[10] as String?,
      layoutMode: fields[11] as String?,
      accentColor: fields[12] as int?,
      isDeleted: fields[13] == null ? false : fields[13] as bool,
      deletedAt: fields[14] as DateTime?,
      status: fields[15] == null ? 0 : fields[15] as int?,
      ideaStatus: fields[16] == null ? 0 : fields[16] as int,
      isActive: fields[17] == null ? true : fields[17] as bool,
      metadata: (fields[18] as Map?)?.cast<String, dynamic>(),
    );
  }

  @override
  void write(BinaryWriter writer, Block obj) {
    writer
      ..writeByte(18)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.content)
      ..writeByte(2)
      ..write(obj.type)
      ..writeByte(3)
      ..write(obj.childrenIds)
      ..writeByte(4)
      ..write(obj.createdAt)
      ..writeByte(5)
      ..write(obj.updatedAt)
      ..writeByte(7)
      ..write(obj.parentId)
      ..writeByte(8)
      ..write(obj.isExpanded)
      ..writeByte(9)
      ..write(obj.checklist)
      ..writeByte(10)
      ..write(obj.reminders)
      ..writeByte(11)
      ..write(obj.layoutMode)
      ..writeByte(12)
      ..write(obj.accentColor)
      ..writeByte(13)
      ..write(obj.isDeleted)
      ..writeByte(14)
      ..write(obj.deletedAt)
      ..writeByte(15)
      ..write(obj.status)
      ..writeByte(16)
      ..write(obj.ideaStatus)
      ..writeByte(17)
      ..write(obj.isActive)
      ..writeByte(18)
      ..write(obj.metadata);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BlockAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class BlockTypeAdapter extends TypeAdapter<BlockType> {
  @override
  final int typeId = 1;

  @override
  BlockType read(BinaryReader reader) {
    switch (reader.readByte()) {
      case 0:
        return BlockType.note;
      case 1:
        return BlockType.task;
      case 2:
        return BlockType.heading;
      case 3:
        return BlockType.quote;
      case 4:
        return BlockType.person;
      case 5:
        return BlockType.debt;
      case 6:
        return BlockType.appointment;
      default:
        return BlockType.note;
    }
  }

  @override
  void write(BinaryWriter writer, BlockType obj) {
    switch (obj) {
      case BlockType.note:
        writer.writeByte(0);
        break;
      case BlockType.task:
        writer.writeByte(1);
        break;
      case BlockType.heading:
        writer.writeByte(2);
        break;
      case BlockType.quote:
        writer.writeByte(3);
        break;
      case BlockType.person:
        writer.writeByte(4);
        break;
      case BlockType.debt:
        writer.writeByte(5);
        break;
      case BlockType.appointment:
        writer.writeByte(6);
        break;
    }
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BlockTypeAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
