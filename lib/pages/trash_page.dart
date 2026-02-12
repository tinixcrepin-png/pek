import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../services/block_service.dart';
import '../models/block_model.dart';
import 'dart:convert';

class TrashPage extends StatelessWidget {
  const TrashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final trash = context.watch<BlockService>().trashedBlocks;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Corbeille"),
        actions: [
          if (trash.isNotEmpty)
            IconButton(
              icon: const Icon(LucideIcons.trash2, color: Colors.red),
              tooltip: "Vider la corbeille",
              onPressed: () async {
                 final confirm = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Vider la corbeille ?'),
                      content: const Text('Cette action est irréversible.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
                        TextButton(
                          style: TextButton.styleFrom(foregroundColor: Colors.red),
                          onPressed: () => Navigator.pop(context, true), 
                          child: const Text('Vider')
                        ),
                      ],
                    ),
                  );
                  if (confirm == true) {
                    context.read<BlockService>().emptyTrash();
                  }
              },
            ),
        ],
      ),
      body: trash.isEmpty 
        ? const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(LucideIcons.beaker, size: 64, color: Colors.grey),
                SizedBox(height: 16),
                Text("Corbeille vide", style: TextStyle(fontSize: 18, color: Colors.grey)),
              ],
            ),
          )
        : Builder(
            builder: (context) {
              // 1. Sort Decreasing Date (LIFO)
              final sortedTrash = List<Block>.from(trash);
              sortedTrash.sort((a, b) => (b.deletedAt ?? DateTime(0)).compareTo(a.deletedAt ?? DateTime(0)));

              // 2. Group
              final financeBlocks = sortedTrash.where((b) => b.metadata != null && (b.metadata!.containsKey('transactions') || b.metadata!.containsKey('totalAmount'))).toList();
              final otherBlocks = sortedTrash.where((b) => !financeBlocks.contains(b)).toList();

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (financeBlocks.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text("Finance (Dettes & Créanciers)", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.blueGrey)),
                    ),
                    ...financeBlocks.map((b) => _buildTrashItem(context, b, isFinance: true)),
                    const SizedBox(height: 24),
                  ],

                  if (otherBlocks.isNotEmpty) ...[
                     const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text("Notes & Blocs", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.blueGrey)),
                    ),
                    ...otherBlocks.map((b) => _buildTrashItem(context, b, isFinance: false)),
                  ],
                ],
              );
            }
          ),
    );
  }

  Widget _buildTrashItem(BuildContext context, Block block, {required bool isFinance}) {
    return Card(
      elevation: 0,
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: isFinance ? Colors.teal.withOpacity(0.1) : Colors.orange.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            isFinance ? LucideIcons.wallet : LucideIcons.fileText, 
            color: isFinance ? Colors.teal : Colors.orange,
            size: 20
          ),
        ),
        title: Text(
           _getPlainText(block.content),
           style: const TextStyle(fontWeight: FontWeight.w500),
           maxLines: 1, 
           overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          "Supprimé le ${_formatDate(block.deletedAt)}",
          style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12),
        ),
        trailing: Row(
           mainAxisSize: MainAxisSize.min,
           children: [
             IconButton(
               icon: const Icon(LucideIcons.rotateCcw, color: Colors.green),
               tooltip: "Restaurer",
               onPressed: () {
                 context.read<BlockService>().restoreFromTrash(block.id);
               },
             ),
             IconButton(
               icon: const Icon(LucideIcons.trash, color: Colors.red),
               tooltip: "Supprimer définitivement",
               onPressed: () {
                 context.read<BlockService>().deletePermanently(block.id);
               },
             ),
           ],
        ),
      ),
    );
  }

  String _getPlainText(String content) {
    if (content.isEmpty) return 'Sans titre';
    try {
      final List<dynamic> json = jsonDecode(content);
      for (var op in json) {
        if (op['insert'] is String) {
          return op['insert'].toString().trim().replaceAll('\n', ' ');
        }
      }
    } catch (_) {
      return content;
    }
    return 'Sans titre';
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return "-";
    return "${dt.day}/${dt.month} à ${dt.hour}:${dt.minute.toString().padLeft(2, '0')}";
  }
}
