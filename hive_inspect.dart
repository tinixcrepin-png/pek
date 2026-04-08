import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'lib/models/block_model.dart';
import 'lib/models/agenda_event_model.dart';
import 'lib/models/reminder_model.dart';

void main() async {
  await Hive.initFlutter();
  Hive.registerAdapter(BlockAdapter());
  Hive.registerAdapter(BlockTypeAdapter());
  Hive.registerAdapter(ChecklistItemAdapter());
  Hive.registerAdapter(RecurrenceTypeAdapter());

  final box = await Hive.openBox<Block>('blocks');
  
  print("--- MODULES (Roots) ---");
  for (final block in box.values) {
    if (block.parentId == null && !block.isDeleted) {
       print("ROOT: ${block.id} | ${block.content}");
    }
  }
  
  print("Done.");
}
