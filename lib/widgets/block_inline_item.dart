import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../models/block_model.dart';
import '../services/block_service.dart';

class BlockInlineItem extends StatefulWidget {
  final Block block;
  final void Function(Block)? onZoom;

  const BlockInlineItem({
    super.key,
    required this.block,
    this.onZoom,
  });

  @override
  State<BlockInlineItem> createState() => _BlockInlineItemState();
}

class _BlockInlineItemState extends State<BlockInlineItem> {
  bool _isExpanded = false;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.block.isExpanded;
  }

  @override
  void didUpdateWidget(BlockInlineItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.block.isExpanded != oldWidget.block.isExpanded) {
      _isExpanded = widget.block.isExpanded;
    }
  }

  void _toggleExpansion() {
    setState(() {
      _isExpanded = !_isExpanded;
    });
    context.read<BlockService>().toggleExpansion(widget.block.id, _isExpanded);
  }

  @override
  Widget build(BuildContext context) {
    final textContent = _getPlainText(widget.block.content);
    final hasChildren = widget.block.childrenIds.isNotEmpty;
    final isHeading = widget.block.type == BlockType.heading;
    final isQuote = widget.block.type == BlockType.quote;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => widget.onZoom?.call(widget.block),
          onDoubleTap: hasChildren 
            ? _toggleExpansion
            : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 0.0, vertical: 4.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                 // Expansion Toggle (Caret)
                 if (hasChildren)
                   GestureDetector(
                     onTap: _toggleExpansion,
                     child: Padding(
                       padding: const EdgeInsets.only(left: 8, right: 4, top: 4),
                       child: Icon(
                         _isExpanded ? LucideIcons.chevronDown : LucideIcons.chevronRight,
                         size: 16,
                         color: Colors.grey,
                       ),
                     ),
                   )
                 else
                    const SizedBox(width: 28), // Indent equivalent

                // Bullet / Checkbox
                GestureDetector(
                   onTap: () {
                     context.read<BlockService>().toggleTaskCompletion(widget.block.id);
                   },
                   child: Padding(
                     padding: const EdgeInsets.only(top: 4, right: 8),
                     child: _buildStatusIcon(widget.block),
                   ),
                ),
                
                // Content
                Expanded(
                  child: Text(
                    textContent.isEmpty ? '...' : textContent,
                    style: TextStyle(
                      fontSize: isHeading ? 18 : 16,
                      fontWeight: isHeading ? FontWeight.bold : FontWeight.normal,
                      fontStyle: isQuote ? FontStyle.italic : FontStyle.normal,
                      height: 1.4,
                      color: widget.block.isCompleted ? Colors.grey : Theme.of(context).textTheme.bodyLarge?.color,
                      decoration: widget.block.isCompleted ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        
        // Children (Recursive)
        if (_isExpanded)
           Padding(
             padding: const EdgeInsets.only(left: 24.0), // Indent children
             child: FutureBuilder<List<Block>>(
               future: context.read<BlockService>().getChildren(widget.block.id),
               builder: (context, snapshot) {
                 if (!snapshot.hasData) return const Padding(padding: EdgeInsets.all(8), child: SizedBox(height: 10, width: 10, child: CircularProgressIndicator(strokeWidth: 2)));
                 final children = snapshot.data!;
                 return Column(
                   children: children.map((child) => BlockInlineItem(
                     block: child,
                     onZoom: widget.onZoom,
                   )).toList(),
                 );
               },
             ),
           ),
      ],
    );
  }

  Widget _buildStatusIcon(Block block) {
    if (block.type == BlockType.task) {
      // 0: Todo, 1: Done, 2: InProgress
      if (block.status == 1) {
        return const Icon(LucideIcons.checkSquare, size: 18, color: Colors.green);
      } else if (block.status == 2) {
        return const Icon(LucideIcons.circleDot, size: 18, color: Colors.orangeAccent); // Continuous Action
      } else {
        return Icon(LucideIcons.square, size: 18, color: Colors.grey[500]);
      }
    } else if (block.type == BlockType.heading) {
      return Icon(LucideIcons.hash, size: 18, color: Colors.grey[500]);
    } else if (block.type == BlockType.quote) {
      return Icon(LucideIcons.quote, size: 18, color: Colors.grey[500]);
    } else {
      return Icon(LucideIcons.dot, size: 18, color: Colors.grey[500]);
    }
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
      final text = buffer.toString().trim();
      return text;
    } catch (e) {
      return content;
    }
  }
}
