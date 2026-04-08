import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' hide Block;
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../models/block_model.dart';
import '../services/block_service.dart';
import '../services/focus_service.dart';
import 'block_editor.dart';
import 'modules/checklist_module_widget.dart';
import 'block_content_widget.dart';

class BlockOutlinerItem extends StatefulWidget {
  final Block block;
  final int depth;
  final VoidCallback? onFocusNext;
  final bool isHighlighted;
  final QuillController? quillController; // Cached controller from parent
  final Widget? dragHandle; // NEW: Specific handle for reordering
  final Widget? trailing; // NEW: Trailing widget

  const BlockOutlinerItem({
    super.key,
    required this.block,
    this.depth = 0,
    this.onFocusNext,
    this.isHighlighted = false,
    this.quillController,
    this.dragHandle,
    this.trailing,
  });

  @override
  State<BlockOutlinerItem> createState() => _BlockOutlinerItemState();
}

class _BlockOutlinerItemState extends State<BlockOutlinerItem>
    with AutomaticKeepAliveClientMixin {
  bool _isExpanded = false;
  bool _isEditing = false;
  final FocusNode _focusNode = FocusNode();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.block.isExpanded;
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(BlockOutlinerItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Preserver expansion state from model
    if (widget.block.isExpanded != oldWidget.block.isExpanded) {
      _isExpanded = widget.block.isExpanded;
    }
    // Fix: Force expand if checklist added
    final oldChecklist = oldWidget.block.checklist;
    final newChecklist = widget.block.checklist;
    if ((oldChecklist == null || oldChecklist.isEmpty) && (newChecklist != null && newChecklist.isNotEmpty)) {
      _isExpanded = true;
      // Sync model just in case
      // context.read<BlockService>().toggleExpansion(widget.block.id, true); 
      // toggleExpansion updates DB which updates stream, so we rely on stream update initially, 
      // but checking local state prevents flicker.
    }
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

  void _toggleExpansion() {
    setState(() {
      _isExpanded = !_isExpanded;
    });
    context.read<BlockService>().toggleExpansion(widget.block.id, _isExpanded);
  }

  void _enableEditing() {
    setState(() {
      _isEditing = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required by AutomaticKeepAliveClientMixin
    final hasChildren = widget.block.childrenIds.isNotEmpty;
    final hasChecklist = widget.block.checklist != null && widget.block.checklist!.isNotEmpty;
    final canExpand = hasChildren || hasChecklist;

    return Material(
      key: ValueKey(widget.block.id),
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        // The Block Content - Wrapped in GestureDetector to ensure tapping anywhere focuses editor
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
             if (!_isEditing) _enableEditing();
          },
          child: BlockContentWidget(
            block: widget.block,
            isExpanded: _isExpanded,
            onToggleExpand: _toggleExpansion,
            showChevron: canExpand,
            isHighlighted: widget.isHighlighted,
            quillController: widget.quillController,
            dragHandle: widget.dragHandle,
            trailing: widget.trailing,
          ),
        ),

        // 4. Recursive Children
        if (_isExpanded && hasChildren)
          Padding( // Added padding for better hierarchy visualization if needed, though user said "no visual indentation". 
            // We keep it visually flat but logically hierarchical? User said "visual hierarchy so child notes appear as siblings without indentation" in previous context?
            // User request A: "Les 4 espaces initiaux...".
            // Previous request: "so child notes appear as siblings without indentation".
            // Implementation: No padding.
            padding: EdgeInsets.zero,
            child: FutureBuilder<List<Block>>(
              future: context.read<BlockService>().getChildren(widget.block.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                  return const SizedBox(height: 10); 
                }
                if (!snapshot.hasData) return const SizedBox.shrink();
                
                final children = snapshot.data!;
                return Column(
                  children: children.map((child) => BlockOutlinerItem(
                    block: child,
                    depth: widget.depth + 1,
                  )).toList(),
                );
              },
            ),
          ),
      ],
    ),
  );
}
  // _getPlainText removed as it's not needed here anymore
}
