import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../services/block_service.dart';
import '../../models/block_model.dart';
import '../../models/agenda_event_model.dart';
import '../../utils/time_format_utils.dart';
import '../../pages/block_page.dart';
import '../../pages/rdv_form_page.dart';
import '../../pages/idea_detail_page.dart';
import '../../widgets/add_appointment_dialog.dart';
import 'finance_immersion.dart';

class RdvImmersionPage extends StatefulWidget {
  final String blockId;
  const RdvImmersionPage({super.key, required this.blockId});

  @override
  State<RdvImmersionPage> createState() => _RdvImmersionPageState();
}

class _RdvImmersionPageState extends State<RdvImmersionPage> {
  
  @override
  Widget build(BuildContext context) {
    final blockService = context.watch<BlockService>();
    final agendaEntries = blockService.getGlobalAgenda()
        .where((e) => e.type != 'rappel_alerte')
        .toList();
    
    // Split Next / Others
    AgendaEvent? nextEvent;
    List<AgendaEvent> otherEvents = [];
    
    if (agendaEntries.isNotEmpty) {
      nextEvent = agendaEntries.first;
      if (agendaEntries.length > 1) {
        otherEvents = agendaEntries.sublist(1);
      }
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
             // --- HEADER ---
             Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Row(
                   children: [
                      IconButton(
                         onPressed: () => Navigator.pop(context),
                         icon: const Icon(LucideIcons.arrowLeft, color: Colors.white30),
                      ),
                      const Spacer(),
                      const Text("AGENDA GLOBAL", style: TextStyle(color: Colors.white54, fontSize: 10, letterSpacing: 2)),
                      const Spacer(),
                      const SizedBox(width: 48),
                   ],
                ),
             ),

             // --- HERO SECTION (Next Event) ---
             if (nextEvent != null)
                Expanded(
                   flex: 4,
                   child: _buildHeroSection(nextEvent),
                )
             else
                Expanded(flex: 4, child: _buildEmptyState()),

             // --- LIST SECTION (Upcoming) ---
             Expanded(
                flex: 6,
                child: Container(
                   width: double.infinity,
                   decoration: BoxDecoration(
                      color: const Color(0xFF0A0A0A),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                      border: Border(top: BorderSide(color: Colors.white.withOpacity(0.05))),
                   ),
                   child: otherEvents.isEmpty 
                      ? const Center(child: Text("Rien d'autre prévu", style: TextStyle(color: Colors.white10)))
                      : ListView.separated(
                         padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                         itemCount: otherEvents.length,
                         separatorBuilder: (_, __) => const SizedBox(height: 16),
                         itemBuilder: (context, index) {
                            final entry = otherEvents[index];
                            return _buildListItem(entry);
                         },
                      ),
                ),
             ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
     return const Center(
        child: Column(
           mainAxisAlignment: MainAxisAlignment.center,
           children: [
              Icon(LucideIcons.calendarClock, color: Colors.white10, size: 64),
              SizedBox(height: 16),
              Text("Calme plat sur l'horizon", style: TextStyle(color: Colors.white30)),
           ],
        ),
     );
  }

  Widget _buildHeroSection(AgendaEvent event) {
     final now = DateTime.now();
     final diff = event.date.difference(now);
     final fmt = getFormattedDuration(diff, isFullText: true);
     final dateStr = DateFormat('EEEE d MMM à HH:mm', 'fr_FR').format(event.date);

     return GestureDetector(
        onTap: () => _handleEventTap(event),
        child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(32),
            gradient: LinearGradient(
                colors: [event.color.withValues(alpha: 0.15), Colors.black],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
            ),
            border: Border.all(color: event.color.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
                // Left: Magazine Layout (Number + Unit below)
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                      Text(
                        fmt.number,
                        style: TextStyle(
                            color: event.color,
                            fontSize: 56,
                            fontWeight: FontWeight.w200,
                            height: 1.0,
                        ),
                      ),
                      Text(
                        fmt.unit,
                        style: TextStyle(
                            color: event.color,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.0,
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 24),
                
                // Right: Info
                Expanded(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            event.title,
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                            maxLines: 2, overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                        Text(
                            dateStr,
                            style: const TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                      ],
                  ),
                ),
            ],
          ),
        ),
     );
  }

  Widget _buildListItem(AgendaEvent event) {
     final day = DateFormat('dd').format(event.date);
     final month = DateFormat('MMM', 'fr_FR').format(event.date).toUpperCase().replaceAll('.', '');
     
     final now = DateTime.now();
     final diff = event.date.difference(now);
     final delay = getDelayChipText(diff);

     return GestureDetector(
        onTap: () => _handleEventTap(event),
        child: Row(
          children: [
            // Date Box (Category Color)
            Container(
                width: 50, height: 50,
                decoration: BoxDecoration(
                  color: event.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: event.color.withValues(alpha: 0.2)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                      Text(day, style: TextStyle(color: event.color, fontSize: 16, fontWeight: FontWeight.bold)),
                      Text(month, style: TextStyle(color: event.color.withValues(alpha: 0.6), fontSize: 10)),
                  ],
                ),
            ),
            const SizedBox(width: 16),
            
            // Icon + Title
            Expanded(
                child: Row(
                  children: [
                    Icon(event.icon, size: 14, color: Colors.white24),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                          event.title,
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w400),
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
            ),
            
            // Delay Chip (Color based on event)
            Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: event.color.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: event.color.withValues(alpha: 0.15)),
                ),
                child: Text(
                  delay,
                  style: TextStyle(color: event.color, fontSize: 10, fontWeight: FontWeight.w600),
                ),
            ),
          ],
        ),
     );
  }

  void _handleEventTap(AgendaEvent event) {
    if (event.blockId == null) return;
    
    final blockService = context.read<BlockService>();
    final block = blockService.getBlockSync(event.blockId!);
    if (block == null) return;

    switch (event.type) {
      // --- 📅 MODULE RDV ---
      case 'rdv':
        // REDIRECTION VERS L'INTERFACE DE MODIFICATION DU RDV EXISTANT
        Navigator.push(context, MaterialPageRoute(builder: (_) => RdvFormPage(existingRdv: event.originalObject as Block?)));
        break;
        
      // --- 💰 MODULES FINANCE ---
      case 'dette':
      case 'creance':
        final isCredit = event.type == 'creance';
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => FinanceImmersionPage(
            blockId: block.parentId ?? '', 
            isCredit: isCredit,
            focusBlockId: block.id,
          )
        ));
        break;

      // --- 💡 MODULE IDÉES ---
      case 'rappel_idee':
        // OUVRIR LA VUE DÉTAILLÉE DE CETTE IDÉE PRÉCISE
        Navigator.push(context, MaterialPageRoute(builder: (_) => IdeaDetailPage(idea: event.originalObject as Block)));
        break;

      // --- ✅ MODULE LISTES ---
      case 'rappel_liste':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => BlockPage(blockId: event.blockId!)));
        break;

      case 'rappel_note':
      default:
        // Fallback for generic rappels or notes
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => BlockPage(blockId: event.blockId!)));
    }
  }

}
