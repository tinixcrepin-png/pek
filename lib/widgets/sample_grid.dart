import 'dart:io';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../models/block_model.dart';
import 'sample_item.dart';

/// Widget to display multiple consecutive samples in a compact grid
class SampleGrid extends StatelessWidget {
  final List<Block> samples;
  final List<Block> allSamples;
  final bool isHighlighted;

  const SampleGrid({
    super.key,
    required this.samples,
    required this.allSamples,
    this.isHighlighted = false,
  });

  void _openGallery(BuildContext context, Block selectedSample) {
    final initialIndex = allSamples.indexWhere((b) => b.id == selectedSample.id);
    
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black87,
        pageBuilder: (context, _, __) => GalleryViewer(
          samples: allSamples,
          initialFlatIndex: initialIndex >= 0 ? initialIndex : 0,
        ),
        transitionsBuilder: (context, animation, _, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (samples.isEmpty) return const SizedBox.shrink();

    // Display up to 4 samples in a 2x2 grid
    final displaySamples = samples.take(4).toList();
    final hasMore = samples.length > 4;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isHighlighted 
            ? Colors.amber.withOpacity(0.05) 
            : Colors.white.withOpacity(0.02),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isHighlighted 
              ? Colors.amber.withOpacity(0.3) 
              : Colors.white.withOpacity(0.08),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Grid of thumbnails
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1,
            ),
            itemCount: displaySamples.length,
            itemBuilder: (context, index) {
              final sample = displaySamples[index];
              // Get first file path from the new filePaths format
              final paths = sample.metadata?['filePaths'];
              final filePath = (paths is List && paths.isNotEmpty) 
                  ? paths.first as String?
                  : sample.metadata?['filePath'] as String?;
              final mediaType = sample.metadata?['mediaType'] as String?;

              return GestureDetector(
                onTap: () => _openGallery(context, sample),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.1),
                      width: 1,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: _buildThumbnail(filePath, mediaType),
                  ),
                ),
              );
            },
          ),
          
          // "View all" indicator if more than 4 samples
          if (hasMore)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    LucideIcons.image,
                    size: 14,
                    color: Colors.white.withOpacity(0.4),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '+${samples.length - 4} autres',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.4),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildThumbnail(String? filePath, String? mediaType) {
    if (filePath == null) {
      return Center(
        child: Icon(
          LucideIcons.fileQuestion,
          color: Colors.grey.withOpacity(0.5),
          size: 24,
        ),
      );
    }

    if (mediaType == 'image') {
      return Image.file(
        File(filePath),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return Center(
            child: Icon(
              LucideIcons.imageOff,
              color: Colors.grey.withOpacity(0.5),
              size: 24,
            ),
          );
        },
      );
    }

    if (mediaType == 'audio') {
      return Container(
        color: Colors.purple.withOpacity(0.1),
        child: Center(
          child: Icon(
            LucideIcons.music,
            color: Colors.purple.withOpacity(0.6),
            size: 32,
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
