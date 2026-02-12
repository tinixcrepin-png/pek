import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // For Clipboard
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../models/block_model.dart';
import '../models/reminder_model.dart';
import '../services/block_service.dart';
import '../services/focus_service.dart';
import 'block_editor.dart';
import 'modules/checklist_module_widget.dart';
import 'modules/reminder_module_widget.dart';
import 'modules/reminder_config_sheet.dart';
import 'green_dot_menu.dart';

class BlockContentWidget extends StatefulWidget {
  final Block block;
  final bool isExpanded;
  final VoidCallback? onToggleExpand;
  final bool showChevron;
  final bool isRoot;
  final bool isHighlighted;

  const BlockContentWidget({
    super.key,
    required this.block,
    required this.isExpanded,
    this.onToggleExpand,
    this.showChevron = true,
    this.isRoot = false,
    this.isHighlighted = false,
  });

  @override
  State<BlockContentWidget> createState() => _BlockContentWidgetState();
}

class _BlockContentWidgetState extends State<BlockContentWidget> {
  bool _isEditing = false;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (_focusNode.hasFocus) {
      context.read<FocusService>().setFocus(widget.block.id);
    } else {
      setState(() {
        _isEditing = false;
      });
    }
  }

  void _enableEditing() {
    setState(() {
      _isEditing = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
      // Ensure cursor at end
      // Note: QuillController usually handles this if selection is not set, 
      // but we can enforce it.
      // However, BlockEditor manages its own controller. 
      // We can't easily access it here without a ref or accessing via provider if it was stored.
      // But _focusNode interactions usually just focus. 
      // Ideally, BlockEditor should listen to focus and set selection to end if it was empty.
    });
  }

  @override
  Widget build(BuildContext context) {
    final textContent = _getPlainText(widget.block.content);
    final isHeading = widget.block.type == BlockType.heading;
    final isQuote = widget.block.type == BlockType.quote;

    // Layout Mode Logic
    final isChecklistFocus = widget.block.layoutMode == 'checklist_focus' && widget.isRoot;
    
    // In Checklist Focus:
    // - Editor is displayed (as Title).
    // - Checklist is displayed immediately below.
    // - We might want to style the editor differently or ensure checklist is always expanded.

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0),
      child: AnimatedContainer(
         duration: const Duration(milliseconds: 300),
         padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
         decoration: BoxDecoration(
           color: widget.isHighlighted 
             ? (widget.block.accentColor != null 
                 ? Color(widget.block.accentColor!).withOpacity(0.15) 
                 : Colors.yellow.withOpacity(0.2))
             : Colors.transparent,
           borderRadius: BorderRadius.circular(8),
           border: widget.isHighlighted 
             ? Border.all(color: (widget.block.accentColor != null 
                 ? Color(widget.block.accentColor!).withOpacity(0.3) 
                 : Colors.yellow.withOpacity(0.5)))
             : null,
         ),
         child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Expansion Caret (Hidden in Root usually, but controlled by showChevron)
          if (!widget.isRoot || (widget.isRoot && !isChecklistFocus)) 
          InkWell(
            onTap: widget.showChevron ? widget.onToggleExpand : null,
            child: SizedBox(
              width: 24,
              height: 24,
              child: widget.showChevron 
                ? Icon(
                    widget.isExpanded ? LucideIcons.chevronDown : LucideIcons.chevronRight, 
                    size: 16, 
                    color: Colors.grey
                  )
                : null,
            ),
          ),

          // 2. Block Handle / Menu (Hidden in Root Checklist Focus to declutter?)
          // Let's keep it for context menu (Delete etc) but distinct.
          // 2. Block Handle / Menu (Hidden in Root Checklist Focus to declutter?)
          // Let's keep it for context menu (Delete etc) but distinct.
          GreenDotMenu(
            block: widget.block,
            isRoot: widget.isRoot,
            isHeading: isHeading,
            isQuote: isQuote,
          ),

          // 3. Content Area
          Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // TEXT EDITOR (Title/Content)
                  _isEditing || widget.isRoot
                    ? BlockEditor(
                        blockId: widget.block.id,
                        initialContent: widget.block.content,
                        focusNode: _focusNode,
                      )
                    : GestureDetector(
                        onTap: _enableEditing,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 0),
                          child: Text(
                            textContent.isEmpty ? 'Type slash for commands...' : textContent,
                            style: TextStyle(
                              fontSize: isHeading ? 18 : 15,
                              fontWeight: isHeading ? FontWeight.bold : FontWeight.normal,
                              fontStyle: isQuote ? FontStyle.italic : FontStyle.normal,
                              color: textContent.isEmpty ? Colors.grey[400] : (
                                  widget.block.isCompleted ? Colors.grey : Theme.of(context).textTheme.bodyLarge?.color
                              ),
                              decoration: widget.block.isCompleted ? TextDecoration.lineThrough : null,
                            ),
                          ),
                        ),
                      ),
                  
                  // CHECKLIST
                  // In checklist_focus, we force display and allow adding items easily
                  if ((widget.block.checklist != null && widget.block.checklist!.isNotEmpty && widget.isExpanded) || isChecklistFocus)
                    ChecklistModuleWidget(
                      blockId: widget.block.id,
                      items: widget.block.checklist ?? [],
                      isZoomed: isChecklistFocus, // True if layoutMode is checklist_focus
                      accentColor: widget.block.accentColor, // Pass context color
                    ),

                  // REMINDERS
                 if (widget.block.reminders != null && widget.block.reminders!.isNotEmpty)
                   ReminderModuleWidget(
                     blockId: widget.block.id,
                     reminders: _parseReminders(widget.block.reminders!),
                   ),
                ],
              ),
            ),
        ],
      ),
     ),
    );
  }

  Future<bool?> _showDeleteConfirmation(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Supprimer la note ?"),
        content: const Text("Voulez-vous vraiment mettre cette note à la corbeille ?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Annuler"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text("Supprimer"),
          ),
        ],
      ),
    );
  }

  String _getPlainText(String content) {
    if (content.isEmpty) return '';
    try {
      final List<dynamic> json = jsonDecode(content);
      final buffer = StringBuffer();
      for (var op in json) {
        if (op['insert'] is String) {
          buffer.write(op['insert']);
        }
      }
      return buffer.toString().trim();
    } catch (e) {
      return content;
    }
  }

  List<Reminder> _parseReminders(String remindersJson) {
    try {
      final List<dynamic> json = jsonDecode(remindersJson);
      return json.map((item) => Reminder.fromJson(item as Map<String, dynamic>)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<void> _showReminderConfig(BuildContext context) async {
    final reminder = await showModalBottomSheet<Reminder>(
      context: context,
      isScrollControlled: true,
      builder: (context) => const ReminderConfigSheet(),
    );

    if (reminder != null && context.mounted) {
      context.read<BlockService>().addReminder(widget.block.id, reminder);
    }
  }
}

