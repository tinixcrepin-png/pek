import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'dart:convert'; // For jsonDecode
import '../../models/block_model.dart';
import '../../services/block_service.dart';

class ShoppingImmersionPage extends StatefulWidget {
  final String blockId;
  const ShoppingImmersionPage({super.key, required this.blockId});

  @override
  State<ShoppingImmersionPage> createState() => _ShoppingImmersionPageState();
}

class _ShoppingImmersionPageState extends State<ShoppingImmersionPage> {
  
  String _cleanTitle(String content) {
    if (content.trim().startsWith('[{"insert"')) {
       try {
          final List<dynamic> delta = jsonDecode(content);
          if (delta.isNotEmpty) {
             return delta[0]['insert'].toString().trim();
          }
       } catch (e) {
          return "Liste de courses";
       }
    }
    return content;
  }

  @override
  Widget build(BuildContext context) {
    final blockService = context.watch<BlockService>();
    final block = blockService.box.get(widget.blockId);

    if (block == null) return const Scaffold(backgroundColor: Colors.black);

    final checklist = block.checklist ?? [];
    
    // Sort: Unchecked (To Buy) at TOP, Checked (Bought) at BOTTOM.
    final sortedList = List<ChecklistItem>.from(checklist);
    sortedList.sort((a, b) {
      if (a.isChecked == b.isChecked) return 0;
      if (!a.isChecked) return -1; // Unchecked first
      return 1;
    });

    final toBuy = checklist.where((i) => !i.isChecked).toList();
    final bought = checklist.where((i) => i.isChecked).toList();
    
    // Segmented Bar Logic
    final totalItems = checklist.length;
    final boughtCount = bought.length;

    return Scaffold(
      backgroundColor: Colors.black, // OLED Pure Black
      body: SafeArea(
        child: Column(
          children: [
             // 0. SEGMENTED PROGRESS BAR (Top)
             if (totalItems > 0)
               Padding(
                 padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                 child: Row(
                    children: List.generate(totalItems, (index) {
                       // Visual Order: Green (Done) then Grey (To Do)
                       // If we have 3 done and 7 total.
                       // Index 0, 1, 2 should be Green.
                       // Index 3, 4, 5, 6 should be Grey.
                       
                       final isDoneSegment = index < boughtCount;
                       
                       return Expanded(
                          child: Container(
                             height: 4,
                             margin: const EdgeInsets.symmetric(horizontal: 2), // 4px gap total (2+2)
                             decoration: BoxDecoration(
                                color: isDoneSegment ? const Color(0xFF39FF14) : Colors.white12, // Neon Green vs Dark Grey
                                borderRadius: BorderRadius.circular(2),
                             ),
                          ),
                       );
                    }),
                 ),
               ),

             // Header minimalist (Click to close or Swipe Down)
             GestureDetector(
               onTap: () => Navigator.of(context).pop(),
               child: Container(
                 width: double.infinity,
                 padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 24),
                 color: Colors.transparent, // Hitbox
                 child: Row(
                   mainAxisAlignment: MainAxisAlignment.spaceBetween,
                   children: [
                      const Icon(LucideIcons.chevronDown, color: Colors.white30),
                      Text(
                        _cleanTitle(block.content).toUpperCase(),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          letterSpacing: 3,
                          color: Colors.white30,
                          fontSize: 12,
                          fontWeight: FontWeight.bold
                        ),
                      ),
                      const SizedBox(width: 24), // Balance
                   ],
                 ),
               ),
             ),
             
             // The List
             Expanded(
               child: ListView(
                 padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
                 children: [
                    // 1. TO BUY ITEMS (Top)
                    ...toBuy.map((item) => _buildShoppingItem(context, blockService, block, item)),

                    if (bought.isNotEmpty) ...[
                       const SizedBox(height: 40),
                       const Divider(color: Colors.white10),
                       const Padding(
                         padding: EdgeInsets.symmetric(vertical: 8.0),
                         child: Text("DÉJÀ FAIT / PANIER", style: TextStyle(color: Colors.white24, fontSize: 10, letterSpacing: 1)),
                       ),
                       // 2. BOUGHT ITEMS (Bottom)
                       ...bought.map((item) => _buildShoppingItem(context, blockService, block, item)),
                    ],
                    
                    const SizedBox(height: 80), // Bottom padding
                 ],
               ),
             ),
          ],
        ),
      ),
    );
  }

  Widget _buildShoppingItem(BuildContext context, BlockService service, Block block, ChecklistItem item) {
    final isBought = item.isChecked;
    
    return GestureDetector(
      onTap: () {
         _toggleItem(service, block, item);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        margin: const EdgeInsets.symmetric(vertical: 12), // Generous spacing
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: const BoxDecoration(),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Text
            Expanded(
              child: Text(
                item.text,
                style: TextStyle(
                   // Typography: Giant White vs Small Gray
                   fontSize: isBought ? 16 : 32, 
                   fontWeight: isBought ? FontWeight.normal : FontWeight.bold,
                   color: isBought ? Colors.white24 : Colors.white, 
                   decoration: isBought ? TextDecoration.lineThrough : null,
                   decorationColor: Colors.white24,
                   height: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _toggleItem(BlockService service, Block block, ChecklistItem item) {
     if (!item.isChecked) {
        HapticFeedback.mediumImpact(); // Immediate Feedback for "Done"
     } else {
        HapticFeedback.lightImpact(); // Undo
     }

     // Update logic
     final newChecklist = block.checklist!.map((i) {
        if (i.id == item.id) {
           return ChecklistItem(
              id: i.id,
              text: i.text,
              isChecked: !i.isChecked,
              isDaily: i.isDaily,
           );
        }
        return i;
     }).toList();
     
     // Optimistic update handled by local state re-render on notifyListeners
     final newBlock = block.copyWith(checklist: newChecklist);
     // Use public API instead of accessing box/protected members directly
     service.saveBlock(newBlock);
  }
}
