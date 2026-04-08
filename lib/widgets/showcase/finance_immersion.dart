
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:intl/intl.dart';
import '../../models/block_model.dart';
import '../../services/block_service.dart';
import 'dart:ui';
import 'dart:convert';
import 'package:url_launcher/url_launcher.dart';

class FinanceImmersionPage extends StatefulWidget {
  final String blockId;
  final bool isCredit; // True = Créanciers (Green), False = Dettes (Pink)
  final String? focusBlockId; // Optional: Highlight this person

  const FinanceImmersionPage({
    super.key, 
    required this.blockId, 
    required this.isCredit,
    this.focusBlockId,
  });

  @override
  State<FinanceImmersionPage> createState() => _FinanceImmersionPageState();
}

class _DebtItem {
  final Block personBlock;
  final Map<String, dynamic> transaction;
  final int txIndex; // Index in the transactions list
  
  _DebtItem(this.personBlock, this.transaction, this.txIndex);
}

class _FinanceImmersionPageState extends State<FinanceImmersionPage> {
  final ScrollController _scrollController = ScrollController();
  
  @override
  void initState() {
    super.initState();
    if (widget.focusBlockId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Simple logic: we don't know the exact offset easily without keys, 
        // but we can try to find the item in the list if needed or just highlight it.
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }
  
  String _getDisplayName(Block block) {
    try {
      final List<dynamic> json = jsonDecode(block.content);
      String text = "";
      for (var op in json) {
        if (op['insert'] is String) text += op['insert'];
      }
      return text.trim();
    } catch (_) {
      return block.content.trim();
    }
  }

  @override
  Widget build(BuildContext context) {
    final blockService = context.watch<BlockService>();
    final allBlocks = blockService.getAllBlocks();
    
    // Parent Block
    final parentBlock = allBlocks.firstWhere(
      (b) => b.id == widget.blockId, 
      orElse: () => Block(id: 'err', content: '', type: BlockType.heading, childrenIds: [], createdAt: DateTime.now(), updatedAt: DateTime.now()),
    );

    // Person Blocks
    final personBlocks = parentBlock.childrenIds
        .map((id) => allBlocks.firstWhere((b) => b.id == id, orElse: () => Block(id: 'x', content: '', type: BlockType.person, childrenIds: [], createdAt: DateTime.now(), updatedAt: DateTime.now())))
        .where((b) => b.id != 'x' && !b.isDeleted)
        .toList();

    // FLATTEN: Create distinct debt items (Active & Paid)
    final List<_DebtItem> activeDebts = [];
    final List<_DebtItem> paidDebts = [];
    
    for (var person in personBlocks) {
       final meta = person.metadata ?? {};
       final transactions = meta['transactions'];
       
       if (transactions is List) {
          for (int i = 0; i < transactions.length; i++) {
             final tx = transactions[i];
             if (tx is Map) {
                final item = _DebtItem(person, Map<String, dynamic>.from(tx), i);
                if (tx['isPaid'] == true) {
                   paidDebts.add(item);
                } else {
                   activeDebts.add(item);
                }
             }
          }
       } else {
          // Legacy check
          final legacyAmount = ((meta['totalAmount'] ?? meta['amount'] ?? 0) as num).toDouble();
          final isPaid = meta['isPaid'] == true;
          if (legacyAmount > 0) {
             // Create a fake transaction wrapper for legacy
             final fakeTx = {
                'id': 'legacy',
                'amount': legacyAmount,
                'date': meta['dueDate'],
                'isPaid': isPaid
             };
             final item = _DebtItem(person, fakeTx, -1);
             if (isPaid) paidDebts.add(item);
             else activeDebts.add(item);
          }
       }
    }

    // SORT active debts by due date (urgent first)
    activeDebts.sort((a, b) {
       final dateAStr = a.transaction['date'];
       final dateBStr = b.transaction['date'];
       if (dateAStr == null) return 1;
       if (dateBStr == null) return -1;
       final dateA = DateTime.tryParse(dateAStr) ?? DateTime(2100);
       final dateB = DateTime.tryParse(dateBStr) ?? DateTime(2100);
       return dateA.compareTo(dateB);
    });

    // Calculate Total
    double totalAmount = 0.0;
    for (var item in activeDebts) {
       totalAmount += ((item.transaction['amount'] ?? 0) as num).toDouble();
    }

    final displayTotal = widget.isCredit ? totalAmount : -totalAmount;
    final displayTotalStr = widget.isCredit 
        ? "\$${totalAmount.toStringAsFixed(0)}" 
        : "-\$${totalAmount.toStringAsFixed(0)}";

    final primaryColor = widget.isCredit ? Colors.tealAccent : const Color(0xFFFF4081);
    final title = widget.isCredit ? "TOTAL À RECOUVRER" : "TOTAL À RÉGLER";
    
    return Scaffold(
      backgroundColor: Colors.black,
      
      // NEW FAB POSITION
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddDialog(context, primaryColor, blockService),
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 10,
        shape: const CircleBorder(),
        child: const Icon(LucideIcons.plus, size: 28),
      ),

      body: SafeArea(
        child: Column(
          children: [
            // HEADER
            Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                   left: 20, top: 20,
                   child: IconButton(
                      icon: const Icon(LucideIcons.chevronLeft, color: Colors.white54),
                      onPressed: () => Navigator.pop(context),
                   ),
                ),
                // Removed Top Right Add Button
                
                Padding(
                  padding: const EdgeInsets.only(top: 60, bottom: 40),
                  child: Column(
                    children: [
                      Text(
                         title,
                         style: TextStyle(
                            color: primaryColor.withOpacity(0.6),
                            fontSize: 12, 
                            fontWeight: FontWeight.bold, 
                            letterSpacing: 2
                         ),
                      ),
                      const SizedBox(height: 8),
                      Stack(
                         children: [
                            ImageFiltered(
                               imageFilter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                               child: Text(
                                  displayTotalStr,
                                  style: TextStyle(
                                     fontSize: 80,
                                     fontWeight: FontWeight.bold,
                                     color: primaryColor.withOpacity(0.5),
                                     height: 1.0,
                                  ),
                               ),
                            ),
                             Text(
                               displayTotalStr,
                               style: TextStyle(
                                  fontSize: 80,
                                  fontWeight: FontWeight.bold,
                                  color: primaryColor,
                                  height: 1.0,
                                  shadows: [
                                     BoxShadow(color: primaryColor.withOpacity(0.5), blurRadius: 30, spreadRadius: 10),
                                  ]
                               ),
                            ),
                         ],
                      ),
                      if (activeDebts.isNotEmpty)
                         Text(
                            "${activeDebts.length} ${widget.isCredit ? 'CRÉANCES' : 'DETTES'} EN ATTENTE",
                            style: const TextStyle(color: Colors.white30, fontSize: 12, letterSpacing: 1),
                         ),
                    ],
                  ),
                ),
              ],
            ),

            // LIST
            Expanded(
               child: ListView(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 80), // Bottom padding for FAB
                  children: [
                     ...activeDebts.map((item) {
                       final isFocused = item.personBlock.id == widget.focusBlockId;
                       return _buildDebtCard(context, item, primaryColor, blockService, isFocused: isFocused);
                     }),
                     
                     if (paidDebts.isNotEmpty) ...[
                        const SizedBox(height: 40),
                        Center(
                           child: Text(
                              "TERMINÉS",
                              style: TextStyle(color: Colors.white24, fontSize: 12, letterSpacing: 3, fontWeight: FontWeight.bold),
                           ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 60, vertical: 20),
                          child: Container(height: 1, color: Colors.white10),
                        ),
                        ...paidDebts.map((item) => _buildPaidCard(item)),
                     ]
                  ],
               ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDebtCard(BuildContext context, _DebtItem item, Color color, BlockService service, {bool isFocused = false}) {
     final name = _getDisplayName(item.personBlock);
     final amount = ((item.transaction['amount'] ?? 0) as num).toDouble();
     final phone = item.personBlock.metadata?['phone'] as String?;
     final dateStrRaw = item.transaction['date'];
     
     // Date Logic
     String dateDisplay = "Aucune échéance";
     bool isLate = false;
     bool isUrgent = false;

     if (dateStrRaw != null) {
        final date = DateTime.tryParse(dateStrRaw);
        if (date != null) {
          if (date.year == DateTime.now().year) {
             dateDisplay = "Échéance ${DateFormat('d MMM').format(date)}";
          } else {
             dateDisplay = "Échéance ${DateFormat('d MMMM yyyy').format(date)}";
          }
          
          final diff = date.difference(DateTime.now()).inDays;
          isLate = date.isBefore(DateTime.now());
          isUrgent = !isLate && diff <= 2; // Urgent if within 2 days (but not late yet? or include late?)
          // User said: "couleur rouge de la date même par la couleur quand c'est proche comme 1 ou 2 jours"
          // So Red if Late OR Urgent.
        }
     }
     
     final displayAmountStr = widget.isCredit 
         ? "\$${amount.toStringAsFixed(0)}" 
         : "-\$${amount.toStringAsFixed(0)}";
         
     final dateColor = (isLate || isUrgent) ? const Color(0xFFFF4081) : Colors.white38;
     final dateWeight = (isLate || isUrgent) ? FontWeight.bold : FontWeight.w500;

     return Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        decoration: BoxDecoration(
           color: isFocused ? color.withOpacity(0.05) : const Color(0xFF111111),
           borderRadius: BorderRadius.circular(24),
           border: Border.all(
              color: isFocused ? color.withOpacity(0.5) : Colors.white.withOpacity(0.08),
              width: isFocused ? 2 : 1,
           ),
        ),
        child: Row(
           children: [
              // Avatar
              CircleAvatar(
                 radius: 28,
                 backgroundColor: color.withOpacity(0.1),
                 child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 20),
                 ),
              ),
              const SizedBox(width: 16),
              
              // DETAILS
              Expanded(
                 child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                       Text(
                          name,
                          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis,
                       ),
                       const SizedBox(height: 6),
                       Text(
                          isLate ? "EN RETARD" : dateDisplay,
                          style: TextStyle(
                             color: dateColor, 
                             fontSize: 12,
                             fontWeight: dateWeight
                          ),
                       ),
                    ],
                 ),
              ),
              
              const SizedBox(width: 12),

              // ACTIONS
              Column(
                 crossAxisAlignment: CrossAxisAlignment.end,
                 children: [
                    Text(
                       displayAmountStr,
                       style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    
                    Row(
                       children: [
                             Padding(
                               padding: const EdgeInsets.only(right: 8.0),
                               child: InkWell(
                                  onTap: () => _launchCall(context, phone),
                                  borderRadius: BorderRadius.circular(20),
                                  child: Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                       shape: BoxShape.circle,
                                       border: Border.all(color: Colors.white24),
                                    ),
                                    child: Icon(LucideIcons.phone, size: 14, color: (phone != null && phone.isNotEmpty) ? Colors.white70 : Colors.white24),
                                  ),
                               ),
                             ),

                          InkWell(
                             onTap: () => _showPayDialog(context, item, service), 
                             borderRadius: BorderRadius.circular(20),
                             child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                decoration: BoxDecoration(
                                   gradient: LinearGradient(
                                      colors: widget.isCredit 
                                         ? [Colors.tealAccent.withOpacity(0.2), Colors.teal.withOpacity(0.1)] 
                                         : [const Color(0xFFFF4081), const Color(0xFFF50057)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight
                                   ),
                                   borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                   widget.isCredit ? "REÇU" : "PAYER",
                                   style: TextStyle(
                                      color: widget.isCredit ? Colors.tealAccent : Colors.white, 
                                      fontSize: 10, 
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1
                                   ),
                                ),
                             ),
                          ),
                       ],
                    ),
                 ],
              )
           ],
        ),
     );
  }

  Widget _buildPaidCard(_DebtItem item) {
     final name = _getDisplayName(item.personBlock);
     final dateStrRaw = item.transaction['date'];
     String dateDisplay = "";
      if (dateStrRaw != null) {
        final date = DateTime.tryParse(dateStrRaw);
        if (date != null) dateDisplay = "le ${DateFormat('d MMM').format(date)}";
     }
     
     return Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(20),
         decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.05)),
         ),
         child: Row(
            children: [
               CircleAvatar(
                  radius: 20,
                  backgroundColor: Colors.white.withOpacity(0.05),
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: const TextStyle(color: Colors.white24, fontWeight: FontWeight.bold),
                 ),
               ),
               const SizedBox(width: 16),
               Expanded(
                   child: Column(
                       crossAxisAlignment: CrossAxisAlignment.start,
                       children: [
                          Text(name, style: const TextStyle(color: Colors.white38, fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text("Remboursé $dateDisplay", style: const TextStyle(color: Colors.white12, fontSize: 12)),
                       ],
                   ),
               ),
               Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                     color: Colors.green.withOpacity(0.1),
                     borderRadius: BorderRadius.circular(12),
                     border: Border.all(color: Colors.green.withOpacity(0.2)),
                  ),
                  child: const Row(
                     children: [
                        Text("REMBOURSÉ", style: TextStyle(color: Colors.green, fontSize: 8, letterSpacing: 1, fontWeight: FontWeight.bold)),
                        SizedBox(width: 4),
                        Icon(Icons.check_circle, size: 10, color: Colors.green),
                     ],
                  ),
               )
            ],
         ),
     );
  }

  void _showPayDialog(BuildContext context, _DebtItem item, BlockService service) {
     final name = _getDisplayName(item.personBlock);
     final amount = ((item.transaction['amount'] ?? 0) as num).toDouble();
     
     showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
           backgroundColor: const Color(0xFF1E1E1E),
           title: Text(widget.isCredit ? "Marquer comme reçu ?" : "Marquer comme payé ?", style: const TextStyle(color: Colors.white)),
           content: Text(
               widget.isCredit 
                  ? "Confirmer la réception de \$$amount de $name ?"
                  : "Confirmer le remboursement de \$$amount à $name ?",
               style: const TextStyle(color: Colors.white70)),
           actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Annuler", style: TextStyle(color: Colors.white54))),
              TextButton(
                 onPressed: () {
                    // Update Transaction
                    final meta = Map<String, dynamic>.from(item.personBlock.metadata ?? {});
                    final transactions = List<dynamic>.from(meta['transactions'] ?? []);
                    
                    if (item.txIndex >= 0 && item.txIndex < transactions.length) {
                       final tx = Map<String, dynamic>.from(transactions[item.txIndex]);
                       tx['isPaid'] = true;
                       transactions[item.txIndex] = tx; // Update in place
                       meta['transactions'] = transactions;
                       
                       service.updateBlock(item.personBlock.copyWith(metadata: meta));
                    } else if (item.txIndex == -1) {
                       // Legacy case
                       meta['isPaid'] = true;
                       service.updateBlock(item.personBlock.copyWith(metadata: meta));
                    }
                    
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                       content: Text(widget.isCredit ? "Paiement reçu !" : "Dette réglée !"),
                       backgroundColor: Colors.green,
                       duration: const Duration(seconds: 1),
                    ));
                 },
                 child: const Text("Confirmer", style: TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
              ),
           ],
        ),
     );
  }

  Future<void> _launchCall(BuildContext context, String? phone) async {
     if (phone == null || phone.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
           content: Text("Aucun numéro de téléphone enregistré."),
           duration: Duration(seconds: 2),
        ));
        return;
     }
     final uri = Uri(scheme: 'tel', path: phone);
     if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
     }
  }

  void _showAddDialog(BuildContext context, Color color, BlockService blockService) {
     final nameController = TextEditingController();
     final amountController = TextEditingController();
     DateTime selectedDate = DateTime.now().add(const Duration(days: 30));

     showDialog(
        context: context,
        builder: (ctx) => StatefulBuilder(
           builder: (ctx, setDialogState) => AlertDialog(
              backgroundColor: const Color(0xFF1E1E1E),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              content: Column(
                 mainAxisSize: MainAxisSize.min,
                 children: [
                    Text(
                       widget.isCredit ? "NOUVELLE CRÉANCE" : "NOUVELLE DETTE",
                       style: TextStyle(color: Colors.white38, fontSize: 10, letterSpacing: 2, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    
                    // Amount
                    IntrinsicWidth(
                      child: TextField(
                         controller: amountController,
                         textAlign: TextAlign.center,
                         style: const TextStyle(fontSize: 48, fontWeight: FontWeight.bold, color: Colors.white),
                         keyboardType: const TextInputType.numberWithOptions(decimal: true),
                         decoration: InputDecoration(
                            hintText: "0",
                            prefixText: "\$",
                            prefixStyle: TextStyle(color: color.withOpacity(0.5), fontSize: 48),
                            border: InputBorder.none,
                            hintStyle: TextStyle(color: Colors.white10),
                         ),
                         autofocus: true,
                      ),
                    ),
                    
                    const SizedBox(height: 24),

                    // Name
                    Container(
                       padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                       decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white.withOpacity(0.05)),
                       ),
                       child: TextField(
                          controller: nameController,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 16),
                          decoration: InputDecoration(
                             hintText: widget.isCredit ? "Qui vous doit ?" : "À qui dois-tu ?",
                             border: InputBorder.none,
                             hintStyle: TextStyle(color: Colors.white24),
                             icon: Icon(LucideIcons.user, color: Colors.white24, size: 16),
                          ),
                       ),
                    ),
                    
                    const SizedBox(height: 12),
                    
                    // Date
                    InkWell(
                       onTap: () async {
                          final picked = await showDatePicker(
                             context: ctx,
                             initialDate: selectedDate,
                             firstDate: DateTime.now(),
                             lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
                          );
                          if (picked != null) setDialogState(() => selectedDate = picked);
                       },
                       child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                             borderRadius: BorderRadius.circular(20),
                             border: Border.all(color: Colors.white10),
                          ),
                          child: Row(
                             mainAxisSize: MainAxisSize.min,
                             children: [
                                Text(
                                   "Échéance: ${DateFormat('d MMM').format(selectedDate)}",
                                   style: const TextStyle(fontSize: 12, color: Colors.white38),
                                ),
                                const SizedBox(width: 6),
                                const Icon(LucideIcons.calendar, size: 12, color: Colors.white38),
                             ],
                          ),
                       ),
                    ),

                    const SizedBox(height: 32),

                    SizedBox(
                       width: double.infinity,
                       child: ElevatedButton(
                          onPressed: () async {
                             final name = nameController.text.trim();
                             final amount = double.tryParse(amountController.text.replaceAll(',', '.')) ?? 0.0;
                             
                             if (name.isNotEmpty && amount > 0) {
                                // LOGIC: Check if person exists
                                final allBlocks = blockService.getAllBlocks();
                                final parent = allBlocks.firstWhere((b) => b.id == widget.blockId);
                                final children = parent.childrenIds.map((id) => allBlocks.firstWhere((b) => b.id == id)).toList();
                                
                                Block? existingPerson;
                                try {
                                   existingPerson = children.firstWhere((b) {
                                      final bName = _getDisplayName(b).toLowerCase();
                                      final metaName = (b.metadata?['contactName'] as String? ?? '').toLowerCase();
                                      return bName == name.toLowerCase() || metaName == name.toLowerCase();
                                   });
                                } catch (_) {}

                                if (existingPerson != null) {
                                   // ADD TRANSACTION TO EXISTING
                                   final meta = Map<String, dynamic>.from(existingPerson.metadata ?? {});
                                   final txs = List<dynamic>.from(meta['transactions'] ?? []);
                                   txs.add({
                                      'id': DateTime.now().millisecondsSinceEpoch.toString(),
                                      'amount': amount,
                                      'date': selectedDate.toIso8601String(),
                                      'isPaid': false
                                   });
                                   meta['transactions'] = txs;
                                   blockService.updateBlock(existingPerson.copyWith(metadata: meta));
                                } else {
                                   // CREATE NEW PERSON
                                   await blockService.createPersonWithParent(
                                      name: name,
                                      parentId: widget.blockId,
                                      initialAmount: amount,
                                      initialDueDate: selectedDate,
                                   );
                                }
                                
                                Navigator.pop(ctx);
                             }
                          },
                          style: ElevatedButton.styleFrom(
                             backgroundColor: color,
                             foregroundColor: Colors.white,
                             padding: const EdgeInsets.symmetric(vertical: 16),
                             shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                             shadowColor: color.withOpacity(0.5), 
                             elevation: 8,
                          ),
                          child: const Text("AJOUTER", style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
                       ),
                    ),
                 ],
              ),
           ),
        ),
     );
  }
}
