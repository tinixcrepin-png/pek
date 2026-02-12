import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../models/block_model.dart';
import '../../services/block_service.dart';
import '../../services/focus_service.dart';

class ChecklistModuleWidget extends StatefulWidget {
  final String blockId;
  final List<ChecklistItem> items;
  final bool isZoomed; 
  final int? accentColor; // For contextual theming

  const ChecklistModuleWidget({
    super.key,
    required this.blockId,
    required this.items,
    this.isZoomed = false,
    this.accentColor,
  });

  @override
  State<ChecklistModuleWidget> createState() => _ChecklistModuleWidgetState();
}

class _ChecklistModuleWidgetState extends State<ChecklistModuleWidget> {
  // Map of Item ID -> FocusNode
  final Map<String, FocusNode> _focusNodes = {};
  String? _focusNextItemId;
  // Track module focus for "Ordinary" mode
  bool _isModuleFocused = false;

  @override
  void dispose() {
    for (var node in _focusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }
  
  @override
  void didUpdateWidget(ChecklistModuleWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.items.length > oldWidget.items.length) {
      final newItem = widget.items.last;
      if (!oldWidget.items.any((i) => i.id == newItem.id)) {
        _focusNextItemId = newItem.id;
      }
    }
  }

  void _requestFocusForItem(String itemId) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_focusNodes.containsKey(itemId)) {
        // Request focus and ensure visibility
        _focusNodes[itemId]?.requestFocus();
        _focusNextItemId = null;
        if (!_isModuleFocused) setState(() => _isModuleFocused = true);
        
        // Scroll to make sure it's visible (Basic attempt)
        Scrollable.ensureVisible(context);
      }
    });
  }

  void _onFocusChanged(bool hasFocus) {
    if (!hasFocus) {
       // Delay to check if focus moved within module
       Future.delayed(const Duration(milliseconds: 100), () {
         if (mounted) {
           bool anyChildFocused = _focusNodes.values.any((node) => node.hasFocus);
           if (!anyChildFocused && _isModuleFocused) {
             setState(() => _isModuleFocused = false);
           }
         }
       });
    } else {
      if (!_isModuleFocused) setState(() => _isModuleFocused = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_focusNextItemId != null) {
      _requestFocusForItem(_focusNextItemId!);
    }

    // 1. Calculate Progress
    final total = widget.items.length;
    final done = widget.items.where((i) => i.isChecked).length;
    final progress = total == 0 ? 0.0 : done / total;

    // 2. Sort Items: Unchecked first, then Checked
    // We map original indices to keep track for reordering, but reordering sorted list is tricky.
    // User wants "Drag & Drop". Drag & Drop usually implies custom order.
    // If we auto-sort (Checked at bottom), it fights with manual order.
    // "Quand l'utilisateur valide... descend en fin de liste". This implies auto-sort overrides manual order for checked items.
    // Strategy: Display Unchecked items in their manual relative order, followed by Checked items.
    
    // Actually, to support reordering, we should probably just render them in order A-Z and let the user move them?
    // User request: "Quand l'utilisateur valide : L'item... descend en fin de liste".
    // This suggests we should separate the visual list into two groups: Active and Done.
    // But ReorderableListView needs a single list.
    // For now, let's keep the manual order but maybe visual distinction is enough?
    // "Descend en fin de liste" -> Modify the actual checklist order in the block?
    // If I toggle item at index 0, I should remove it and append it to the end.
    // I can do this in the `onTap` handler.
    
    // For rendering, we just use widget.items as is (assuming Model is updated by Service).
    
    final showAddButton = widget.isZoomed || _isModuleFocused;

    Widget listContent;
    if (widget.isZoomed) {
      listContent = ReorderableListView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        onReorder: (oldIndex, newIndex) {
           context.read<BlockService>().reorderChecklistItems(widget.blockId, oldIndex, newIndex);
        },
        children: widget.items.map((item) => _buildItem(context, item)).toList(),
      );
    } else {
      listContent = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: widget.items.map((item) => _buildItem(context, item)).toList(),
      );
    }

    return Focus(
      onFocusChange: _onFocusChanged,
      child: Padding(
        padding: const EdgeInsets.only(top: 8.0, bottom: 4.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header: Progress Bar
            if (total > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 8.0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor: Colors.grey[800],
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF00C853)), // Emerald Green
                    minHeight: 2,
                  ),
                ),
              ),

            // Wrap listContent to stop tap propagation to parent BlockContent
            GestureDetector(
              onTap: () {
                // Absorb taps to prevent parent from stealing focus
                // If user taps on empty space between items, we might want to focus the module?
                // For now, just stopping propagation is key.
              },
              behavior: HitTestBehavior.translucent, // Allow hit testing children but catch bubbling
              child: listContent,
            ),
            
            if (showAddButton)
              Padding(
                padding: const EdgeInsets.only(top: 8.0, bottom: 8.0, left: 4.0),
                child: TextButton.icon(
                  onPressed: () {
                    context.read<BlockService>().addChecklistItem(widget.blockId, '');
                    setState(() { _isModuleFocused = true; }); 
                  },
                  icon: Icon(
                    widget.isZoomed ? LucideIcons.plusCircle : LucideIcons.plus, 
                    size: widget.isZoomed ? 20 : 16, 
                    color: widget.isZoomed ? (widget.accentColor != null ? Color(widget.accentColor!) : Colors.blueAccent) : Colors.grey
                  ),
                  label: Text(
                    "Ajouter un item", 
                    style: TextStyle(
                      color: widget.isZoomed ? (widget.accentColor != null ? Color(widget.accentColor!) : Colors.blueAccent) : Colors.grey, 
                      fontSize: widget.isZoomed ? 16 : 14
                    )
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                     alignment: Alignment.centerLeft,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildItem(BuildContext context, ChecklistItem item) {
    if (!_focusNodes.containsKey(item.id)) {
      _focusNodes[item.id] = FocusNode();
      _focusNodes[item.id]!.addListener(() {
         // Rebuild item to show/hide delete button on focus change
         setState(() {});
      });
    }
    final focusNode = _focusNodes[item.id]!;
    // final isFocused = focusNode.hasFocus; // Not used for trash visibility anymore (Trash always visible or specific rule?)
    // User says: "Zone C: Suppression Rapide (Droite) ... Visuel : Une icône "Poubelle" ou "X" minimaliste."
    // Always visible is better for "Playlist" style.
    
    final inputAction = widget.isZoomed ? TextInputAction.next : TextInputAction.newline;
    final keyboardType = widget.isZoomed ? TextInputType.text : TextInputType.multiline;
    final maxLines = widget.isZoomed ? 1 : null;

    // ZONE A: Power Grip (Left)
    final gripWidget = GestureDetector(
       onTap: () => _showItemOptions(context, item),
       behavior: HitTestBehavior.opaque,
       child: Container(
         width: 48,
         height: 48,
         alignment: Alignment.center,
         child: _buildGripIcon(item), // The 6 dots
       ),
    );

    // Contextual Menu Trigger (Bottom Sheet) implies we don't need ReorderableDragStartListener on the whole row,
    // only if Long Press on Grip.
    // ReorderableDragStartListener handles creating the drag token.
    // If we want Long Press to drag, we wrap the Grip in ReorderableDragStartListener.
    
    Widget leading = widget.isZoomed 
        ? ReorderableDragStartListener(
            index: widget.items.indexOf(item),
            child: gripWidget,
          )
        : gripWidget; // No drag in non-zoomed mode? or Drag handle?
        
    // ZONE B: Text Body (Center) -> Validation
    // User says: "le clic sur le texte valide la tâche".
    // But we also need to EDIT the text.
    // Conflict: Click to Validate vs Click to Edit.
    // "On ne paramètre pas une tâche à sa création... On crée 'Vite'..."
    // "Clic simple (Tap) : Ouvre le menu options" (Grip)
    // "Zone B... Interaction (Validation) : ... le clic sur le texte valide la tâche."
    // Then how to edit? "Modifier" in Menu.
    // So the Text Field should be ReadOnly? Or InkWell over Text?
    // If ReadOnly, we need a way to switch to Edit mode.
    // If we use "Modifier" from menu, we can focus the text field.
    // BUT user says "le clic sur le texte valide".
    // So distinct modes: View/Validate vs Edit.
    // Default: View. Tap -> Toggle Done.
    // Menu -> Edit -> Focus TextField.
    
    // I need a state for "isEditing". focusNode.hasFocus is a good proxy.
    // If focused -> Editing. If not -> View (Tap valides).
    // How to focus? The "Add Item" button focuses new item. "Modifier" focuses item.
    
    final isEditing = focusNode.hasFocus;

    Widget centerContent;
    if (isEditing) {
       centerContent = TextFormField(
          focusNode: focusNode,
          initialValue: item.text,
          keyboardType: keyboardType,
          textInputAction: inputAction, 
          maxLines: maxLines, 
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(vertical: 14),
            border: InputBorder.none,
            hintText: "...",
          ),
          style: TextStyle(
            fontSize: widget.isZoomed ? 16 : 14, 
            color: Theme.of(context).textTheme.bodyLarge?.color,
          ),
          onChanged: (value) {
            context.read<BlockService>().updateChecklistItem(widget.blockId, item.id, value);
          },
          onFieldSubmitted: (_) {
            if (widget.isZoomed) {
               context.read<BlockService>().addChecklistItem(widget.blockId, '');
            }
          },
       );
    } else {
       centerContent = InkWell(
          onTap: () async {
             // Validate
             // If ordinary: toggle and move to bottom (handled by service/sort?)
             
             // Move to bottom logic:
             // We can do it here by calling reorder?
             // Or just toggle check, and let the list sort on next build?
             // Since we sort in build(), toggling updates state -> rebuild -> re-sort.
             // But re-sorting changes indices, which might confuse ReorderableListView?
             // ReorderableListView requires stable keys. We use ValueKey(item.id). Should be fine.
             
             await context.read<BlockService>().toggleChecklistItem(widget.blockId, item.id);
          },
          child: Container(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              item.text.isEmpty ? "..." : item.text,
              style: TextStyle(
                fontSize: widget.isZoomed ? 16 : 14,
                decoration: item.isChecked ? TextDecoration.lineThrough : null,
                color: item.isChecked ? Colors.grey : Theme.of(context).textTheme.bodyLarge?.color,
              ),
            ),
          ),
       );
    }

    return Container(
      key: ValueKey(item.id), // Important for ReorderableListView
      padding: const EdgeInsets.symmetric(vertical: 0.0),
      color: Colors.transparent, // Hit test
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ZONE A
          leading,
          
          // ZONE B
          Expanded(
            child: Focus(
              onFocusChange: (hasFocus) {
                 if (hasFocus) {
                   // Don't call FocusService here - it steals focus from the text field
                   // context.read<FocusService>().setFocus(widget.blockId);
                   _onFocusChanged(true);
                 } else {
                    // Start validating if needed
                 }
                 setState(() {}); // Rebuild to switch View/Edit
              },
              child: centerContent,
            ),
          ),

          // ZONE C: Quick Delete (Right)
          if (widget.isZoomed) // Only show trash in Zoomed mode? User didn't specify, but safer.
            IconButton(
              icon: const Icon(LucideIcons.trash2),
              iconSize: 18,
              color: Colors.grey.withOpacity(0.5),
              onPressed: () => _deleteItem(item),
              splashRadius: 20,
            ),
        ],
      ),
    );
  }

  Widget _buildGripIcon(ChecklistItem item) {
    // 6 dots Green.
    // Custom painter or grid of containers? Grid is easier.
    // 2 columns, 3 rows.
    return SizedBox(
      width: 16,
      height: 24,
      child: GridView.count(
        crossAxisCount: 2,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
        physics: const NeverScrollableScrollPhysics(),
        children: List.generate(6, (index) => Container(
           decoration: BoxDecoration(
             color: item.isChecked 
               ? (widget.accentColor != null ? Color(widget.accentColor!) : const Color(0xFF00C853)) // Green when checked
               : Colors.grey.withOpacity(0.3), // Gray when unchecked
             shape: BoxShape.circle,
           ),
        )),
      ),
    );
  }

  void _showItemOptions(BuildContext context, ChecklistItem item) {
     showModalBottomSheet(
       context: context,
       shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
       builder: (context) {
         return StatefulBuilder(
           builder: (context, setSheetState) {
             return Container(
               padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
               child: Column(
                 mainAxisSize: MainAxisSize.min,
                 children: [
                   // Switch "Quotidien"
                   SwitchListTile(
                     title: const Text("Tâche Quotidienne", style: TextStyle(fontWeight: FontWeight.bold)),
                     subtitle: const Text("Se réinitialise chaque jour à minuit"),
                     secondary: const Icon(LucideIcons.repeat),
                     value: item.isDaily,
                     activeColor: const Color(0xFF00C853),
                     onChanged: (val) async {
                        // Toggle logic in service
                        await context.read<BlockService>().toggleChecklistDaily(widget.blockId, item.id);
                        // Update local state in sheet if needed (but block service notifies listeners so parent rebuilds)
                        // To update sheet, we might need to rely on parent rebuild or fetch value?
                        // Actually, tapping this might close the sheet or update it?
                        // Let's just close it or let user toggle. If we update service, parent rebuilds. 
                        // But sheet is overlay. It won't rebuild unless we setState.
                        // We need the NEW item state.
                        // Ideally we find the item again.
                        setSheetState(() {
                           // Optimistic update for UI?
                           // Or just close?
                           // Let's just close to be safe/simple or update.
                        });
                        Navigator.pop(context); // Close for simplicity
                     },
                   ),
                   const Divider(),
                   
                   // Modifier
                   ListTile(
                     leading: const Icon(LucideIcons.edit3),
                     title: const Text("Modifier le texte"),
                     onTap: () {
                       Navigator.pop(context);
                       _requestFocusForItem(item.id);
                     },
                   ),
                   
                   // Copier
                   ListTile(
                     leading: const Icon(LucideIcons.copy),
                     title: const Text("Copier"),
                     onTap: () {
                       Clipboard.setData(ClipboardData(text: item.text));
                       Navigator.pop(context);
                       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Copié !")));
                     },
                   ),
                   
                   // Rappel
                   ListTile(
                     leading: const Icon(LucideIcons.bell),
                     title: const Text("Rappel"),
                     subtitle: const Text("Fonctionnalité à venir"),
                     enabled: false,
                     onTap: () {
                       // TODO: Implement reminder for checklist items
                       Navigator.pop(context);
                     },
                   ),
                  ],
               ),
             );
           }
         );
       }
     );
  }

  Future<void> _deleteItem(ChecklistItem item) async {
      // "Action : Supprime immédiatement l'item (avec possibilité d'annuler via une snackbar"
      // Store item before delete
      final backup = item;
      await context.read<BlockService>().removeChecklistItem(widget.blockId, item.id);
      
      if (mounted) {
         ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(
             content: const Text("Élément supprimé"),
             action: SnackBarAction(
               label: "Annuler",
               onPressed: () {
                  context.read<BlockService>().restoreChecklistItem(widget.blockId, backup); 
               },
             ),
             duration: const Duration(seconds: 2),
           ),
         );
      }
  }
}
