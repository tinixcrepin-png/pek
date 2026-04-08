import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../models/block_model.dart';
import '../../models/reminder_model.dart';
import '../../services/block_service.dart';
import '../../services/focus_service.dart';
import '../../services/recurrence_service.dart';
import 'reminder_config_sheet.dart';
import 'recurrence_picker_sheet.dart';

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
  // Map of Item ID -> TextEditingController (inline editing)
  final Map<String, TextEditingController> _controllers = {};
  // Map of Item ID -> debounce Timer
  final Map<String, Timer> _debounceTimers = {};
  String? _focusNextItemId;
  // Track module focus for "Ordinary" mode
  bool _isModuleFocused = false;

  @override
  void dispose() {
    for (var node in _focusNodes.values) {
      node.dispose();
    }
    for (var ctrl in _controllers.values) {
      ctrl.dispose();
    }
    for (var timer in _debounceTimers.values) {
      timer.cancel();
    }
    super.dispose();
  }

  FocusNode _getFocusNode(String itemId) {
    return _focusNodes.putIfAbsent(itemId, () => FocusNode());
  }

  TextEditingController _getController(String itemId, String text) {
    if (!_controllers.containsKey(itemId)) {
      _controllers[itemId] = TextEditingController(text: text);
    }
    return _controllers[itemId]!;
  }

  void _syncController(String itemId, String text) {
    final ctrl = _controllers[itemId];
    if (ctrl != null && ctrl.text != text) {
      final offset = ctrl.selection.baseOffset.clamp(0, text.length);
      ctrl.value = ctrl.value.copyWith(
        text: text,
        selection: TextSelection.collapsed(offset: offset),
      );
    }
  }

  @override
  void didUpdateWidget(ChecklistModuleWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Sync controllers with updated text from Hive
    for (final item in widget.items) {
      _syncController(item.id, item.text);
    }
    // Focus new item if added
    if (widget.items.length > oldWidget.items.length) {
      final newItem = widget.items.last;
      if (!oldWidget.items.any((i) => i.id == newItem.id)) {
        _focusNextItemId = newItem.id;
      }
    }
    // Cleanup stale nodes/controllers
    final currentIds = widget.items.map((i) => i.id).toSet();
    _focusNodes.keys.where((id) => !currentIds.contains(id)).toList().forEach((id) {
      _focusNodes.remove(id)?.dispose();
      _controllers.remove(id)?.dispose();
    });
  }

  void _requestFocusForItem(String itemId) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_focusNodes.containsKey(itemId)) {
        _focusNodes[itemId]?.requestFocus();
        _focusNextItemId = null;
        if (!_isModuleFocused) setState(() => _isModuleFocused = true);
      }
    });
  }

  void _onFocusChanged(bool hasFocus) {
    if (!hasFocus) {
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

  /// Entrée : crée un nouvel item en dessous et déplace le focus
  Future<void> _onEnterPressed(ChecklistItem item) async {
    final blockService = context.read<BlockService>();
    await blockService.addChecklistItem(widget.blockId, '');
    // Focus sera demandé via didUpdateWidget → _focusNextItemId
  }

  /// Backspace sur champ vide : supprime l'item et remonte le focus
  Future<void> _onBackspaceOnEmpty(ChecklistItem item) async {
    final blockService = context.read<BlockService>();
    // Trouver l'item précédent pour y remettre le focus
    final allActive = widget.items.where((i) => !i.isChecked).toList();
    final idx = allActive.indexWhere((i) => i.id == item.id);
    final prevItem = idx > 0 ? allActive[idx - 1] : null;

    await blockService.removeChecklistItem(widget.blockId, item.id);

    if (prevItem != null) {
      _focusNextItemId = prevItem.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _focusNodes[prevItem.id]?.requestFocus();
      });
    }
  }

  /// Debounce save du texte inline
  void _onTextChanged(ChecklistItem item, String newText) {
    _debounceTimers[item.id]?.cancel();
    _debounceTimers[item.id] = Timer(const Duration(milliseconds: 400), () {
      if (mounted) {
        context.read<BlockService>().updateChecklistItem(widget.blockId, item.id, newText);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_focusNextItemId != null) {
      _requestFocusForItem(_focusNextItemId!);
    }

    // 1. Compute visible items:
    //    - Show all unchecked items
    //    - Hide checked recurring items that are waiting for nextOccurrence
    //    - Always show regular (non-recurring) items regardless of isChecked
    final now = DateTime.now();
    final visibleItems = widget.items.where((i) {
      if (i.isChecked) {
        // If it has a nextOccurrence in the future, hide it (Ghost mode)
        if (i.nextOccurrence != null && now.isBefore(i.nextOccurrence!)) {
          return false;
        }
        // If it's a recurring item that's not yet "ghosted" (no nextOccurrence), still show it as checked
      }
      return true;
    }).toList();

    // 2. Calculate Progress (based on visible items only)
    final total = visibleItems.length;
    final done = visibleItems.where((i) => i.isChecked).length;
    final progress = total == 0 ? 0.0 : done / total;

    // 3. Sort Items: Unchecked first, then Checked
    // The list is split visually into two groups for UX: Active and Done.
    // We allow reordering ONLY within the Active group.
    
    final activeItems = visibleItems.where((i) => !i.isChecked).toList();
    final doneItems = visibleItems.where((i) => i.isChecked).toList();

    final showAddButton = widget.isZoomed || _isModuleFocused;

    Widget listContent;
    if (widget.isZoomed) {
      listContent = ReorderableListView(
        // Remove shrinkWrap and fixed physics to allow internal scrolling in Expanded
        footer: Column(
          children: [
            // Done Items (Static within footer)
            if (doneItems.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8.0, horizontal: 16),
                child: Divider(height: 1),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: doneItems.map((item) => _buildItem(context, item, isDoneItem: true)).toList(),
              ),
            ],
          ],
        ),
        proxyDecorator: (child, index, animation) {
          return Material(
            type: MaterialType.transparency,
            child: child,
          );
        },
        onReorder: (oldIndex, newIndex) {
          // Fix: Map local active indices to global indices
          final globalOldIndex = widget.items.indexWhere((i) => i.id == activeItems[oldIndex].id);
          int globalNewIndex;
          if (newIndex < activeItems.length) {
            globalNewIndex = widget.items.indexWhere((i) => i.id == activeItems[newIndex].id);
          } else {
            globalNewIndex = widget.items.indexWhere((i) => i.id == activeItems.last.id) + 1;
          }
          context.read<BlockService>().reorderChecklistItems(widget.blockId, globalOldIndex, globalNewIndex);
        },
        children: activeItems.map((item) => _buildItem(context, item, isDoneItem: false)).toList(),
      );
    } else {
      // Standard View (Not zoomed, often not reorderable or just column)
       listContent = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...activeItems.map((item) => _buildItem(context, item, isDoneItem: false)),
          if (doneItems.isNotEmpty && activeItems.isNotEmpty) const Divider(height: 8),
          ...doneItems.map((item) => _buildItem(context, item, isDoneItem: true)),
        ],
      );
    }

    return Focus(
      onFocusChange: _onFocusChanged,
      child: Padding(
        padding: const EdgeInsets.only(top: 8.0, bottom: 4.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: widget.isZoomed ? MainAxisSize.max : MainAxisSize.min,
          children: [
            // Header: Segmented Progress Bar
            if (total > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 8.0),
                child: _buildSegmentedProgress(total, done),
              ),

             // Issue #2: Add input at the top of items
             if (showAddButton)
               _buildQuickAddRow(context),

             // Wrap listContent to stop tap propagation to parent BlockContent
             if (widget.isZoomed)
               Expanded(
                 child: GestureDetector(
                   onTap: () {},
                   behavior: HitTestBehavior.translucent, 
                   child: listContent,
                 ),
               )
             else
               GestureDetector(
                 onTap: () {},
                 behavior: HitTestBehavior.translucent, 
                 child: listContent,
               ),
             
             // Removed all bottom buttons to avoid confusion (Issue #3)
           ],
         ),
       ),
    );
  }

  Widget _buildQuickAddRow(BuildContext context) {
    final accentCol = widget.accentColor != null ? Color(widget.accentColor!) : const Color(0xFF00C853);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4.0),
      child: InkWell(
        onTap: () async {
          await context.read<BlockService>().addChecklistItem(widget.blockId, '');
          // Focus sera demandé via didUpdateWidget → _focusNextItemId
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: accentCol.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.add, size: 20, color: accentCol),
              ),
              const Expanded(
                child: Text(
                  "Nouvel item...",
                  style: TextStyle(
                    color: Colors.grey,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  Widget _buildItem(BuildContext context, ChecklistItem item, {required bool isDoneItem}) {
    final key = ValueKey(item.id);
    final focusNode = _getFocusNode(item.id);
    final controller = _getController(item.id, item.text);

    // ZONE A: Grip (4 dots) — tap ouvre les options
    final gripWidget = GestureDetector(
       onTap: () => _showItemOptions(context, item),
       behavior: HitTestBehavior.opaque,
       child: Container(
         width: 48,
         height: 48,
         alignment: Alignment.center,
         child: _buildGripIcon(item),
       ),
    );

    Widget leading = (widget.isZoomed && !isDoneItem)
        ? ReorderableDragStartListener(
            index: widget.items.where((i) => !i.isChecked).toList().indexOf(item),
            child: gripWidget,
          )
        : gripWidget;

    // ZONE B: Checkbox + TextField inline
    final accentCol = widget.accentColor != null ? Color(widget.accentColor!) : const Color(0xFF00C853);

    Widget centerContent = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Checkbox
        GestureDetector(
          onTap: () => context.read<BlockService>().toggleChecklistItem(widget.blockId, item.id),
          child: Container(
            width: 22,
            height: 22,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: item.isChecked ? accentCol : Colors.grey.withOpacity(0.5),
                width: 2,
              ),
              color: item.isChecked ? accentCol.withOpacity(0.15) : Colors.transparent,
            ),
            child: item.isChecked
                ? Icon(Icons.check, size: 14, color: accentCol)
                : null,
          ),
        ),
        // TextField inline
        Expanded(
          child: isDoneItem
              // Items cochés : texte simple barré, pas éditable
              ? Text(
                  item.text.isEmpty ? '' : item.text,
                  style: TextStyle(
                    fontSize: widget.isZoomed ? 16 : 14,
                    decoration: TextDecoration.lineThrough,
                    color: Colors.grey.withOpacity(0.5),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    KeyboardListener(
                      focusNode: FocusNode(),
                      onKeyEvent: (event) {
                        if (event is KeyDownEvent &&
                            event.logicalKey == LogicalKeyboardKey.backspace &&
                            controller.text.isEmpty) {
                          _onBackspaceOnEmpty(item);
                        }
                      },
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        style: TextStyle(
                          fontSize: widget.isZoomed ? 16 : 14,
                          color: Colors.white,
                        ),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 12),
                          hintText: '',
                        ),
                        textInputAction: TextInputAction.next,
                        onChanged: (val) => _onTextChanged(item, val),
                        onSubmitted: (_) => _onEnterPressed(item),
                      ),
                    ),
                    if (item.recurrenceType != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.repeat,
                              size: 11,
                              color: Colors.white38,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              RecurrenceService.formatLabel(item),
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white38,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );

    return Material(
      key: key,
      type: MaterialType.transparency,
      child: Container(
        padding: EdgeInsets.zero,
        color: Colors.transparent,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            leading,
            Expanded(child: centerContent),
            // ZONE C: Trash (uniquement sur items actifs)
            if (!isDoneItem)
              IconButton(
                icon: const Icon(Icons.close),
                iconSize: 16,
                color: Colors.grey.withOpacity(0.4),
                onPressed: () => _deleteItem(item),
                splashRadius: 18,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGripIcon(ChecklistItem item) {
    // 4 dots (2x2)
    // V3: Always colored (Logo style)
    final dotColor = widget.accentColor != null 
      ? Color(widget.accentColor!) 
      : const Color(0xFF00C853); // Emerald Green

    return SizedBox(
      width: 14,
      height: 14,
      child: GridView.count(
        crossAxisCount: 2,
        mainAxisSpacing: 3,
        crossAxisSpacing: 3,
        physics: const NeverScrollableScrollPhysics(),
        children: List.generate(4, (index) => Container(
           decoration: BoxDecoration(
             color: dotColor,
             shape: BoxShape.circle,
           ),
        )),
      ),
    );
  }

  // Removed: Old AlertDialog (replaced by _showAddModal for consistency)

  void _showItemOptions(BuildContext context, ChecklistItem item) {
     showModalBottomSheet(
       context: context,
       shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
       builder: (sheetContext) {
         return Container(
           padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
           child: Column(
             mainAxisSize: MainAxisSize.min,
             children: [
                   // Bouton "Récurrence"
                   ListTile(
                     leading: const Icon(LucideIcons.repeat),
                     title: const Text("Tâche Récurrente", style: TextStyle(fontWeight: FontWeight.bold)),
                     subtitle: Text(
                       item.recurrenceType != null || item.isDaily 
                           ? RecurrenceService.formatLabel(item) 
                           : "Aucune",
                       style: TextStyle(
                         color: (item.recurrenceType != null || item.isDaily) 
                             ? const Color(0xFF00C853) 
                             : Colors.grey,
                       ),
                     ),
                     onTap: () {
                        Navigator.pop(sheetContext); // Close options menu
                        RecurrencePickerSheet.show(
                          context,
                          item: item, // it will pass the current ChecklistItem
                          accentColor: widget.accentColor != null ? Color(widget.accentColor!) : const Color(0xFF00C853),
                          blockId: widget.blockId,
                        );
                     },
                   ),
                   const Divider(),
                   
                   // Modifier
                    ListTile(
                      leading: const Icon(LucideIcons.edit3),
                      title: const Text("Modifier le texte"),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _showAddDialog(context, existingItem: item);
                      },
                    ),
                   
                   // Copier
                   ListTile(
                     leading: const Icon(LucideIcons.copy),
                     title: const Text("Copier"),
                     onTap: () {
                       Clipboard.setData(ClipboardData(text: item.text));
                       Navigator.pop(sheetContext);
                       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Copié !")));
                     },
                   ),
                   
                    // Rappel
                    Builder(
                      builder: (tileContext) {
                        final blockService = tileContext.read<BlockService>();
                        final existingReminders = blockService.getReminders(widget.blockId);
                        // Find reminder matching this specific item
                        final itemReminder = existingReminders.cast<Reminder?>().firstWhere(
                          (r) => r != null && r.itemId == item.id && !r.isCompleted,
                          orElse: () => null,
                        );
                        final hasReminder = itemReminder != null;
                        
                        return ListTile(
                          leading: Icon(
                            LucideIcons.bell,
                            color: hasReminder ? Colors.blueAccent : null,
                          ),
                          title: Text(
                            hasReminder ? "Modifier le rappel" : "Rappel",
                            style: TextStyle(
                              fontWeight: hasReminder ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                          subtitle: hasReminder 
                              ? Text("${itemReminder.importance.icon} ${itemReminder.importance.label}", style: const TextStyle(fontSize: 12))
                              : const Text("Ajouter un rappel"),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            ReminderConfigSheet.show(
                              context,
                              existingReminder: itemReminder,
                              itemId: item.id,
                              onSave: (reminder) {
                                if (hasReminder) {
                                  // Update: remove old, add new to ensure itemId is set
                                  blockService.removeReminder(widget.blockId, itemReminder.id);
                                }
                                blockService.addReminder(widget.blockId, reminder);
                              },
                              onDelete: hasReminder 
                                  ? () => blockService.removeReminder(widget.blockId, itemReminder.id)
                                  : null,
                            );
                          },
                        );
                      },
                    ),
                  ],
               ),
             );
           }
         );
       }


  Widget _buildSegmentedProgress(int total, int done) {
    // V2: Segmented Progress Bar
    return LayoutBuilder(
      builder: (context, constraints) {
        final segmentSpacing = 2.0;
        final totalSpacing = segmentSpacing * (total - 1);
        final segmentWidth = (constraints.maxWidth - totalSpacing) / total;
        
        return Row(
          children: List.generate(total, (index) {
            final isComplete = index < done;
            return Container(
              width: segmentWidth,
              height: 4,
              margin: EdgeInsets.only(right: index < total - 1 ? segmentSpacing : 0),
              decoration: BoxDecoration(
                color: isComplete 
                  ? (widget.accentColor != null ? Color(widget.accentColor!) : const Color(0xFF00C853))
                  : Colors.grey[800],
                borderRadius: BorderRadius.circular(2),
              ),
            );
          }),
        );
      },
    );
  }

  void _showAddDialog(BuildContext context, {ChecklistItem? existingItem}) {
    // V3: Modern, "Sober & Actual" Premium Dialog
    final isEdit = existingItem != null;
    final controller = TextEditingController(text: existingItem?.text ?? '');
    final itemId = existingItem?.id; // Capture ID before pageBuilder
    
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: '',
      barrierColor: Colors.black.withOpacity(0.5),
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final curvedAnimation = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutQuart,
        );
        
        return ScaleTransition(
          scale: Tween<double>(begin: 0.9, end: 1.0).animate(curvedAnimation),
          child: FadeTransition(
            opacity: animation,
            child: AlertDialog(
              backgroundColor: const Color(0xFF1A1A1A), // Dark sober background
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
              title: Text(
                isEdit ? "Modifier l'item" : "Nouvel item",
                style: const TextStyle(
                  color: Colors.white, 
                  fontSize: 18, 
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: controller,
                    autofocus: true,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                    decoration: InputDecoration(
                      hintText: "Saisissez votre texte...",
                      hintStyle: TextStyle(color: Colors.grey[600]),
                      filled: true,
                      fillColor: Colors.grey[900]?.withOpacity(0.3),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    onSubmitted: (value) {
                      if (value.trim().isNotEmpty) {
                        if (isEdit && itemId != null) {
                          context.read<BlockService>().updateChecklistItem(widget.blockId, itemId, value);
                        } else {
                          context.read<BlockService>().addChecklistItem(widget.blockId, value);
                        }
                        Navigator.pop(dialogContext);
                      }
                    },
                  ),
                ],
              ),
              actions: [
                // Bouton discret récurrence aligné à gauche
                if (isEdit)
                  Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: IconButton(
                      icon: const Icon(LucideIcons.repeat, size: 20, color: Colors.white54),
                      onPressed: () {
                         Navigator.pop(dialogContext);
                         if (existingItem != null) {
                           RecurrencePickerSheet.show(
                             context,
                             item: existingItem,
                             accentColor: widget.accentColor != null ? Color(widget.accentColor!) : const Color(0xFF00C853),
                             blockId: widget.blockId,
                           );
                         }
                      },
                      tooltip: "Récurrence",
                    ),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text("Annuler", style: TextStyle(color: Colors.grey[400])),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: widget.accentColor != null ? Color(widget.accentColor!) : const Color(0xFF00C853),
                      foregroundColor: Colors.black,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                    onPressed: () {
                      if (controller.text.trim().isNotEmpty) {
                        if (isEdit && itemId != null) {
                          context.read<BlockService>().updateChecklistItem(widget.blockId, itemId, controller.text);
                        } else {
                          context.read<BlockService>().addChecklistItem(widget.blockId, controller.text);
                        }
                        Navigator.pop(dialogContext);
                      }
                    },
                    child: Text(isEdit ? "Enregistrer" : "Ajouter", style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Removed old AddModal (Issue #2: centered dialog or top of items)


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
