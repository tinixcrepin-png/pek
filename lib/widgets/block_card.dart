import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../models/block_model.dart';
import '../services/block_service.dart';

class BlockCard extends StatelessWidget {
  final Block block;
  final VoidCallback? onTap;
  final String? searchSnippet;
  final String? searchQuery;

  const BlockCard({
    super.key,
    required this.block,
    this.onTap,
    this.searchSnippet,
    this.searchQuery,
  });

  @override
  Widget build(BuildContext context) {
    final textContent = BlockService.getPlainText(block.content);
    final hasChildren = block.childrenIds.isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    // Use theme-aware accent color
    final accentColor = block.accentColor != null 
        ? Color(block.accentColor!) 
        : Theme.of(context).primaryColor;
    
    // Checklist Preview logic
    final checklistCount = block.checklist?.length ?? 0;
    final completedCount = block.checklist?.where((item) => item.isChecked).length ?? 0;
    final showChecklistCount = block.layoutMode == 'checklist_focus' && checklistCount > 0;
    final progress = checklistCount > 0 ? completedCount / checklistCount : 0.0;

    return Hero(
      tag: block.id,
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        elevation: 0,
        shape: RoundedRectangleBorder(
           borderRadius: BorderRadius.circular(12),
           // More visible colored border
           side: BorderSide(
             color: block.accentColor != null 
                 ? accentColor.withOpacity(isDark ? 0.6 : 0.4)
                 : (isDark ? Colors.grey.shade800 : Colors.grey.shade200),
             width: block.accentColor != null ? 2.0 : 1.0
           ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    // Content with standard minimum height for consistency
                    Expanded(
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 40),
                        alignment: Alignment.centerLeft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              textContent.isEmpty ? 'Sans titre' : textContent,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                decoration: block.isCompleted ? TextDecoration.lineThrough : null,
                                color: block.isCompleted 
                                    ? (isDark ? Colors.grey.shade600 : Colors.grey.shade500)
                                    : null,
                              ),
                            ),
                            // Unified Progress/Status Subtitle
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Row(
                                children: [
                                  if (checklistCount > 0) ...[
                                    Icon(
                                      completedCount == checklistCount
                                          ? LucideIcons.checkCircle2
                                          : LucideIcons.circle,
                                      size: 11,
                                      color: completedCount == checklistCount
                                          ? Colors.green
                                          : (isDark ? Colors.grey.shade600 : Colors.grey.shade400),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      "$completedCount/$checklistCount terminé(s)",
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: isDark ? Colors.grey.shade500 : Colors.grey.shade600,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  // Always show note count (Children + 1 for root)
                                  Icon(
                                    LucideIcons.layers,
                                    size: 11,
                                    color: isDark ? Colors.grey.shade600 : Colors.grey.shade400,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    "${block.childrenIds.length + 1} note${(block.childrenIds.length + 1) > 1 ? 's' : ''}",
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: isDark ? Colors.grey.shade500 : Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (searchSnippet != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: _buildSnippet(searchSnippet!, searchQuery, context),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              
              // Progress bar for checklist spaces
              if (showChecklistCount && checklistCount > 0)
                Container(
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 0),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.grey.shade800 : Colors.grey.shade100,
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(12),
                      bottomRight: Radius.circular(12),
                    ),
                  ),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: progress,
                    child: Container(
                      decoration: BoxDecoration(
                        color: accentColor,
                        borderRadius: const BorderRadius.only(
                          bottomLeft: Radius.circular(12),
                          bottomRight: Radius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // _getPlainText removed in favor of BlockService.getPlainText

  Widget _buildSnippet(String snippet, String? query, BuildContext context) {
    if (query == null || query.isEmpty) {
      return Text(
        snippet,
        style: const TextStyle(fontSize: 12, color: Colors.grey, fontStyle: FontStyle.italic),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }

    final lowerSnippet = snippet.toLowerCase();
    final lowerQuery = query.toLowerCase();
    
    // Find index of query in snippet to highlight it
    final idx = lowerSnippet.indexOf(lowerQuery);
    if (idx == -1) {
      return Text(
        snippet,
        style: const TextStyle(fontSize: 12, color: Colors.grey, fontStyle: FontStyle.italic),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }

    final beforeText = snippet.substring(0, idx);
    final matchText = snippet.substring(idx, idx + query.length);
    final afterText = snippet.substring(idx + query.length);

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return RichText(
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: const TextStyle(fontSize: 12, color: Colors.grey, fontStyle: FontStyle.italic),
        children: [
          TextSpan(text: beforeText),
          TextSpan(
            text: matchText,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black,
            ),
          ),
          TextSpan(text: afterText),
        ],
      ),
    );
  }
}
