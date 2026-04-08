import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../models/block_model.dart';
import '../services/block_service.dart';
import '../widgets/block_editor.dart';

class IdeaDetailPage extends StatefulWidget {
  final Block idea;

  const IdeaDetailPage({super.key, required this.idea});

  @override
  State<IdeaDetailPage> createState() => _IdeaDetailPageState();
}

class _IdeaDetailPageState extends State<IdeaDetailPage> {
  late Block _currentBlock;

  @override
  void initState() {
    super.initState();
    _currentBlock = widget.idea;
  }

  @override
  Widget build(BuildContext context) {
    const accentColor = Colors.amber; // Ideas color

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, color: Colors.white54),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          "Détail de l'idée",
          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          // Header Stats / Status
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(0.1),
                    shape: BoxShape.circle,
                    border: Border.all(color: accentColor.withOpacity(0.2)),
                  ),
                  child: const Icon(LucideIcons.lightbulb, color: accentColor, size: 24),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("STATUT D'ÉVOLUTION", style: TextStyle(color: Colors.white24, fontSize: 9, letterSpacing: 1)),
                      const SizedBox(height: 4),
                      Row(
                         children: [
                            _buildStatusDot(0, "En attente"),
                            const SizedBox(width: 12),
                            _buildStatusDot(1, "En cours"),
                            const SizedBox(width: 12),
                            _buildStatusDot(3, "Validé"),
                         ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: Colors.white12, height: 32),
          
          // Editor Section
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: BlockEditor(
                blockId: _currentBlock.id,
                initialContent: _currentBlock.content,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusDot(int status, String label) {
    final isActive = _currentBlock.ideaStatus == status;
    return GestureDetector(
       onTap: () {
          setState(() {
             _currentBlock = _currentBlock.copyWith(ideaStatus: status);
             context.read<BlockService>().updateIdeaStatus(_currentBlock.id, status);
          });
       },
       child: Column(
          children: [
             Container(
                width: 12, height: 12,
                decoration: BoxDecoration(
                   color: isActive ? Colors.amber : Colors.white10,
                   shape: BoxShape.circle,
                   boxShadow: isActive ? [BoxShadow(color: Colors.amber.withOpacity(0.5), blurRadius: 4)] : [],
                ),
             ),
             const SizedBox(height: 4),
             Text(label, style: TextStyle(color: isActive ? Colors.white : Colors.white24, fontSize: 8)),
          ],
       ),
    );
  }
}
