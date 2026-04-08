import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

part 'idea_folder_model.g.dart';

@HiveType(typeId: 4)
class IdeaFolder {
  @HiveField(0)
  final String id;
  
  @HiveField(1)
  String name;
  
  @HiveField(2)
  final DateTime createdAt;

  @HiveField(3)
  final DateTime? pinnedAt;

  @HiveField(4)
  final String? parentFolderId;

  @HiveField(5, defaultValue: false)
  bool isSecure;

  @HiveField(6)
  String? cryptoSalt;

  @HiveField(7)
  String? passwordHash;

  @HiveField(8)
  String? recoveryHash;

  @HiveField(9, defaultValue: false)
  bool isBiometricEnabled;

  @HiveField(10)
  DateTime? requiresValidationAt;

  @HiveField(11, defaultValue: false)
  bool isValidated;

  @HiveField(12)
  String? encryptedMasterKeyByPin;

  @HiveField(13)
  String? encryptedMasterKeyByWords;

  @HiveField(14)
  String? encryptedMasterKeyByGrace;

  IdeaFolder({
    required this.id,
    required this.name,
    required this.createdAt,
    this.pinnedAt,
    this.parentFolderId,
    this.isSecure = false,
    this.cryptoSalt,
    this.passwordHash,
    this.recoveryHash,
    this.isBiometricEnabled = false,
    this.requiresValidationAt,
    this.isValidated = false,
    this.encryptedMasterKeyByPin,
    this.encryptedMasterKeyByWords,
    this.encryptedMasterKeyByGrace,
  });

  factory IdeaFolder.create({required String name, String? parentFolderId}) {
    return IdeaFolder(
      id: const Uuid().v4(),
      name: name,
      createdAt: DateTime.now(),
      parentFolderId: parentFolderId,
      isSecure: false,
      isValidated: false,
      isBiometricEnabled: false,
    );
  }

  IdeaFolder copyWith({
    String? name,
    DateTime? pinnedAt,
    bool clearPinnedAt = false,
    String? parentFolderId,
    bool clearParentFolder = false,
    bool? isSecure,
    String? cryptoSalt,
    String? passwordHash,
    String? recoveryHash,
    bool? isBiometricEnabled,
    DateTime? requiresValidationAt,
    bool clearValidationAt = false,
    bool? isValidated,
    String? encryptedMasterKeyByPin,
    String? encryptedMasterKeyByWords,
    String? encryptedMasterKeyByGrace,
    bool clearGraceKey = false,
  }) {
    return IdeaFolder(
      id: id,
      name: name ?? this.name,
      createdAt: createdAt,
      pinnedAt: clearPinnedAt ? null : (pinnedAt ?? this.pinnedAt),
      parentFolderId: clearParentFolder ? null : (parentFolderId ?? this.parentFolderId),
      isSecure: isSecure ?? this.isSecure,
      cryptoSalt: cryptoSalt ?? this.cryptoSalt,
      passwordHash: passwordHash ?? this.passwordHash,
      recoveryHash: recoveryHash ?? this.recoveryHash,
      isBiometricEnabled: isBiometricEnabled ?? this.isBiometricEnabled,
      requiresValidationAt: clearValidationAt ? null : (requiresValidationAt ?? this.requiresValidationAt),
      isValidated: isValidated ?? this.isValidated,
      encryptedMasterKeyByPin: encryptedMasterKeyByPin ?? this.encryptedMasterKeyByPin,
      encryptedMasterKeyByWords: encryptedMasterKeyByWords ?? this.encryptedMasterKeyByWords,
      encryptedMasterKeyByGrace: clearGraceKey ? null : (encryptedMasterKeyByGrace ?? this.encryptedMasterKeyByGrace),
    );
  }
}
