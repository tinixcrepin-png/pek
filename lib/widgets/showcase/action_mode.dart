import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../services/block_service.dart';
import '../../models/block_model.dart';
import 'showcase_widgets.dart';

class ActionMode extends StatelessWidget {
  const ActionMode({super.key});

  @override
  Widget build(BuildContext context) {
    final blockService = context.watch<BlockService>();
    
    // V8 STRICT CLEANUP: Use getStrictModules() (Strict V7 Logic) + Local Deduplication
    // This ensures Rack and Action Mode are perfectly synced and strict.
    final allModules = blockService.getStrictModules();
    final activeModules = allModules.where((b) => b.isShowcaseActive).toList();
    final showcaseBlocks = _filterUniqueModules(activeModules);

    return Column(
      children: [
        // Header / Title (Optional, or explicit "MODE ACTION")
        const SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 60, 24, 16),
            child: Text(
              "Démarrage",
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 2,
                fontFamily: 'Inter',
              ),
            ),
          ),
        ),

        Expanded(
          child: showcaseBlocks.isEmpty
              ? _buildEmptyState()
              : MasonryGridView.count(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  itemCount: showcaseBlocks.length,
                  itemBuilder: (context, index) {
                    final block = showcaseBlocks[index];
                    return _buildSmartWidget(context, block);
                  },
                ),
        ),
      ],
    );
  }

  List<Block> _filterUniqueModules(List<Block> blocks) {
     final List<Block> filtered = [];
     bool hasShopping = false;
     
     for (var b in blocks) {
        final title = b.content.trim().toLowerCase();
        
        // GHOST FILTER: Remove "Système vivant..." or specific ghost
        if (title.contains("système vivant")) continue;

        // V7 STRICT SHOPPING CHECK
        // A block is "Shopping" if:
        // 1. layoutMode == 'shopping_list' (Best case)
        // 2. OR title contains keywords AND type != note (or type is checklist)
        
        bool isShopping = false;
        if (b.layoutMode == 'shopping_list') {
           isShopping = true;
        } else if (title.contains('achat') || title.contains('course') || title.contains('panier') || title.contains('shopping')) {
           // Only consider it shopping if it's NOT just a random note
           if (b.type != BlockType.note) {
              isShopping = true;
           }
        }
        
        if (isShopping) {
           if (!hasShopping) {
              filtered.add(b);
              hasShopping = true;
           }
        } else {
           filtered.add(b);
        }
     }
     return filtered;
  }

  Widget _buildEmptyState() {
    // V7: If empty, show nothing or a very subtle clean state. 
    // User requested: "Si aucun module n'est activé, la vitrine doit être vide ou afficher un état 'vide' propre."
    // No "Module Box".
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(LucideIcons.sparkles, size: 24, color: Colors.white10),
          const SizedBox(height: 8),
          Text(
            "Mode Action en veille",
            style: TextStyle(
              fontSize: 12,
              color: Colors.white12,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSmartWidget(BuildContext context, Block block) {
    // 1. Shopping / Achat (Priority Force Display)
    final title = block.content.trim().toLowerCase();
    if (title.contains('achat') || title.contains('course') || title.contains('panier') || title.contains('shopping') || block.layoutMode == 'shopping_list') {
       return ShowcaseShoppingTile(block: block);
    }
    
    // 2. Finance
    if (block.layoutMode == 'debt_list' || block.layoutMode == 'creditor_list') {
       return ShowcaseFinanceWidget(block: block);
    }
    
    // 3. Ideas
    if (block.layoutMode == 'idea_playlist' || block.id == 'ideas') {
       return ShowcaseIdeaWidget(block: block);
    }

    // 4. Checklist / Focus
    if (block.checklist != null && block.checklist!.isNotEmpty) {
       // Check if there are ANY daily tasks
       final hasDailyTasks = block.checklist!.any((i) => i.isDaily);
       if (hasDailyTasks) {
          return ShowcaseFocusTile(block: block);
       }
       return ShowcaseChecklistWidget(block: block);
    }

    // Default
    return ShowcaseGenericWidget(block: block);
  }
}
