// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'idea_folder_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class IdeaFolderAdapter extends TypeAdapter<IdeaFolder> {
  @override
  final int typeId = 4;

  @override
  IdeaFolder read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return IdeaFolder(
      id: fields[0] as String,
      name: fields[1] as String,
      createdAt: fields[2] as DateTime,
      pinnedAt: fields[3] as DateTime?,
      parentFolderId: fields[4] as String?,
      isSecure: fields[5] == null ? false : fields[5] as bool,
      cryptoSalt: fields[6] as String?,
      passwordHash: fields[7] as String?,
      recoveryHash: fields[8] as String?,
      isBiometricEnabled: fields[9] == null ? false : fields[9] as bool,
      requiresValidationAt: fields[10] as DateTime?,
      isValidated: fields[11] == null ? false : fields[11] as bool,
      encryptedMasterKeyByPin: fields[12] as String?,
      encryptedMasterKeyByWords: fields[13] as String?,
      encryptedMasterKeyByGrace: fields[14] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, IdeaFolder obj) {
    writer
      ..writeByte(15)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.createdAt)
      ..writeByte(3)
      ..write(obj.pinnedAt)
      ..writeByte(4)
      ..write(obj.parentFolderId)
      ..writeByte(5)
      ..write(obj.isSecure)
      ..writeByte(6)
      ..write(obj.cryptoSalt)
      ..writeByte(7)
      ..write(obj.passwordHash)
      ..writeByte(8)
      ..write(obj.recoveryHash)
      ..writeByte(9)
      ..write(obj.isBiometricEnabled)
      ..writeByte(10)
      ..write(obj.requiresValidationAt)
      ..writeByte(11)
      ..write(obj.isValidated)
      ..writeByte(12)
      ..write(obj.encryptedMasterKeyByPin)
      ..writeByte(13)
      ..write(obj.encryptedMasterKeyByWords)
      ..writeByte(14)
      ..write(obj.encryptedMasterKeyByGrace);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is IdeaFolderAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
