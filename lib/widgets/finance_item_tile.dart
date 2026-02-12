import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' hide Block, Text;
import 'package:provider/provider.dart';
import 'dart:convert';
import 'package:intl/intl.dart';
import '../models/block_model.dart';
import '../services/block_service.dart';

/// Tuile financière minimaliste et extensible.
/// Remplace l'ancien DebtPersonCard.
class FinanceItemTile extends StatefulWidget {
  final Block block;
  final bool isDebtMode; // true = Dettes (Rouge), false = Créance (Teal)

  const FinanceItemTile({
    Key? key,
    required this.block,
    required this.isDebtMode,
  }) : super(key: key);

  @override
  State<FinanceItemTile> createState() => _FinanceItemTileState();
}

class _FinanceItemTileState extends State<FinanceItemTile> with SingleTickerProviderStateMixin {
  bool _isExpanded = false;
  bool _showHistory = false;
  
  // Colors Palette
  final Color _urgentRed = const Color(0xFFFF8A80); // Pastel Red
  final Color _successGreen = const Color(0xFFA5D6A7); // Mint Green
  final Color _normalBlue = const Color(0xFF90CAF9); // Soft Blue

  // Helpers
  Map<String, dynamic> get _metadata => widget.block.metadata ?? {};
  
  List<Map<String, dynamic>> get _transactions {
    final list = _metadata['transactions'];
    if (list is List) {
      return list.map((item) => Map<String, dynamic>.from(item as Map)).toList();
    }
    // Migration Legacy
    final legacyAmount = (_metadata['totalAmount'] ?? _metadata['amount'] ?? 0.0) as double;
    if (legacyAmount > 0) {
      return [{
        'id': DateTime.now().millisecondsSinceEpoch.toString(),
        'amount': legacyAmount,
        'date': _metadata['dueDate'],
        'isPaid': _metadata['isPaid'] == true
      }];
    }
    return [];
  }

  double get _balanceAmount => _transactions.where((t) => t['isPaid'] != true).fold(0.0, (sum, t) => sum + (t['amount'] as num).toDouble());
  String get _currency => _metadata['currency'] ?? '\$';

  String _getDisplayName() {
    try {
      final List<dynamic> json = jsonDecode(widget.block.content);
      String text = "";
      for (var op in json) {
        if (op['insert'] is String) text += op['insert'];
      }
      return text.trim();
    } catch (_) {
      return widget.block.content;
    }
  }

  void _updatePhone(String phone, BlockService service) {
    if (phone.isEmpty) return;
    final newMeta = Map<String, dynamic>.from(_metadata);
    newMeta['phone'] = phone;
    service.updateBlockMetadata(widget.block.id, newMeta);
    setState(() {});
  }

  void _addTransaction(BlockService service) {
    DateTime selectedDate = DateTime.now().add(const Duration(days: 30));
    final amountCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final theme = Theme.of(ctx);
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            contentPadding: const EdgeInsets.all(24),
            content: Column(
               mainAxisSize: MainAxisSize.min,
               children: [
                 const Text("Nouveau montant", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                 const SizedBox(height: 24),
                 TextField(
                   controller: amountCtrl,
                   keyboardType: const TextInputType.numberWithOptions(decimal: true),
                   textAlign: TextAlign.center,
                   style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: theme.textTheme.bodyLarge?.color),
                   decoration: InputDecoration(
                     suffixText: "\$",
                     border: InputBorder.none,
                     hintText: "0.00",
                     hintStyle: TextStyle(color: theme.hintColor.withOpacity(0.3)),
                   ),
                   autofocus: true,
                 ),
                 const SizedBox(height: 16),
                 InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: selectedDate,
                        firstDate: DateTime.now(), 
                        lastDate: DateTime.now().add(const Duration(days: 730)),
                      );
                      if (picked != null) setDialogState(() => selectedDate = picked);
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        border: Border.all(color: theme.dividerColor),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.calendar_today, size: 14, color: theme.hintColor),
                          const SizedBox(width: 8),
                          Text(DateFormat('dd MMM yyyy').format(selectedDate), style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                 ),
                 const SizedBox(height: 24),
                 SizedBox(
                   width: double.infinity,
                   child: ElevatedButton(
                     onPressed: () {
                        final added = double.tryParse(amountCtrl.text.replaceAll(',', '.')) ?? 0.0;
                        if (added > 0) {
                          _saveNewTransaction(added, selectedDate, service);
                          Navigator.pop(ctx);
                        }
                     },
                     style: ElevatedButton.styleFrom(
                       backgroundColor: theme.brightness == Brightness.dark ? Colors.white : Colors.black,
                       foregroundColor: theme.brightness == Brightness.dark ? Colors.black : Colors.white,
                       padding: const EdgeInsets.symmetric(vertical: 16),
                       shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                     ),
                     child: const Text("Ajouter"),
                   ),
                 )
               ],
            ),
          );
        }
      )
    );
  }

  void _saveNewTransaction(double amount, DateTime date, BlockService service) {
    final tx = {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'amount': amount,
      'date': date.toIso8601String(),
      'isPaid': false,
    };
    final currentList = _transactions; 
    currentList.add(tx);
    _updateTransactionsBox(currentList, service);
  }

  void _toggleTxPaid(Map<String, dynamic> tx, BlockService service) {
    final currentList = _transactions;
    final index = currentList.indexWhere((t) => t['id'] == tx['id']);
    if (index != -1) {
      currentList[index]['isPaid'] = !(currentList[index]['isPaid'] == true);
      _updateTransactionsBox(currentList, service);
    }
  }

  void _deleteTransaction(Map<String, dynamic> tx, BlockService service) {
    final currentList = _transactions;
    currentList.removeWhere((t) => t['id'] == tx['id']);
    _updateTransactionsBox(currentList, service);
  }

  void _updateTransactionsBox(List<Map<String, dynamic>> list, BlockService service) {
      final newMeta = Map<String, dynamic>.from(_metadata);
      newMeta['transactions'] = list;
      // Recalculate total just in case, though UI computes it dynamically
      newMeta['totalAmount'] = list.fold(0.0, (sum, t) => sum + (t['amount'] as num).toDouble());
      service.updateBlockMetadata(widget.block.id, newMeta);
      setState(() {});
  }
  
  void _deleteBlock(BlockService service) {
    service.deleteBlock(widget.block.id);
  }

  @override
  Widget build(BuildContext context) {
    final blockService = Provider.of<BlockService>(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final txs = _transactions;
    final ongoingTxs = txs.where((t) => t['isPaid'] != true).toList();
    final historyTxs = txs.where((t) => t['isPaid'] == true).toList();
    
    final balance = _balanceAmount;
    final isAllPaid = balance == 0 && txs.isNotEmpty;
    
    // Nearest due date
    DateTime? nextDueDate;
    for (var tx in ongoingTxs) {
      if (tx['date'] != null) {
        final date = DateTime.tryParse(tx['date']);
        if (date != null) {
          if (nextDueDate == null || date.isBefore(nextDueDate)) {
            nextDueDate = date;
          }
        }
      }
    }
    final isLate = nextDueDate != null && DateTime.now().isAfter(nextDueDate);
    
    final statusColor = isLate ? _urgentRed : (isAllPaid ? _successGreen : theme.primaryColor.withOpacity(0.7));

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: isDark ? [] : [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4))
        ],
        border: isDark ? Border.all(color: Colors.grey.withOpacity(0.2)) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ----------------- HEADER (Collapsed) -----------------
          InkWell(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            borderRadius: BorderRadius.vertical(top: const Radius.circular(16), bottom: Radius.circular(_isExpanded ? 0 : 16)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column( // Main Layout Wrapper
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // LEFT: Identity
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _getDisplayName(),
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            if (_metadata.containsKey('phone'))
                              Row(
                                children: [
                                  Icon(Icons.phone_outlined, size: 12, color: theme.hintColor),
                                  const SizedBox(width: 4),
                                  Text(
                                    _metadata['phone'],
                                    style: TextStyle(fontSize: 12, color: theme.hintColor),
                                  )
                                ],
                              ),
                          ],
                        ),
                      ),
                      
                      // RIGHT: Key Figure
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (!isAllPaid)
                            Text(
                              "${balance.toStringAsFixed(0)} $_currency",
                              style: TextStyle(
                                fontSize: 24, 
                                fontWeight: FontWeight.w900,
                                color: theme.textTheme.bodyLarge?.color,
                              ),
                            ),
                          if (isAllPaid)
                            const Icon(Icons.check_circle, color: Color(0xFFA5D6A7), size: 28),
                        ],
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 12),
                  
                  // BOTTOM BAND: Status
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (nextDueDate != null)
                          Text(
                            isLate 
                              ? "En retard depuis le ${DateFormat('dd MMM').format(nextDueDate)}"
                              : "Prochaine échéance : ${DateFormat('dd MMM').format(nextDueDate)}",
                            style: TextStyle(
                              fontSize: 12, 
                              fontWeight: FontWeight.w600,
                              color: isLate ? Colors.red : theme.textTheme.bodyMedium?.color
                            ),
                          )
                        else if (isAllPaid)
                           Text("Rien à signaler", style: TextStyle(fontSize: 12, color: theme.hintColor))
                        else
                           Text("Pas d'échéance", style: TextStyle(fontSize: 12, color: theme.hintColor)),
                      ],
                    ),
                  )
                ],
              ),
            ),
          ),
          
          // ----------------- EXPANDED CONTENT -----------------
          if (_isExpanded) ...[
             const Divider(height: 1),
             
             // 1. ACTIVE LIST (Swipe to Pay)
             ListView.separated(
               shrinkWrap: true,
               physics: const NeverScrollableScrollPhysics(),
               itemCount: ongoingTxs.length,
               separatorBuilder: (_, __) => const Divider(height: 1, indent: 16, endIndent: 16),
               itemBuilder: (ctx, idx) {
                 final item = ongoingTxs[idx];
                 final dateStr = item['date'];
                 final date = dateStr != null ? DateTime.tryParse(dateStr) : null;
                 final isItemLate = date != null && DateTime.now().isAfter(date);

                 return Dismissible(
                   key: Key(item['id']),
                   // Allow swipe both ways: Right=Pay, Left=Delete
                   background: Container(
                     color: _successGreen,
                     alignment: Alignment.centerLeft,
                     padding: const EdgeInsets.symmetric(horizontal: 20),
                     child: const Icon(Icons.check, color: Colors.white),
                   ),
                   secondaryBackground: Container(
                     color: _urgentRed,
                     alignment: Alignment.centerRight,
                     padding: const EdgeInsets.symmetric(horizontal: 20),
                     child: const Icon(Icons.delete_forever, color: Colors.white),
                   ),
                   confirmDismiss: (direction) async {
                     if (direction == DismissDirection.startToEnd) {
                       // Swipe Right -> PAY
                       _toggleTxPaid(item, blockService);
                       return false; // Don't remove row, just update state (move to history or style change)
                     } else {
                       // Swipe Left -> DELETE PERMANENTLY
                       final confirm = await showDialog<bool>(
                         context: context,
                         builder: (ctx) => AlertDialog(
                           title: const Text("Supprimer cette ligne ?"),
                           content: const Text("Cette action est irréversible."),
                           actions: [
                             TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Annuler")),
                             TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Supprimer", style: TextStyle(color: Colors.red))),
                           ],
                         ),
                       );
                       if (confirm == true) {
                         _deleteTransaction(item, blockService);
                         return false; // Rebuild will remove it
                       }
                       return false;
                     }
                   },
                   child: ListTile(
                     leading: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: isItemLate ? _urgentRed.withOpacity(0.1) : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: isItemLate ? Border.all(color: _urgentRed) : Border.all(color: theme.dividerColor),
                        ),
                        child: Text(
                          date != null ? DateFormat('dd MMM').format(date) : "?",
                          style: TextStyle(
                            fontSize: 12, 
                            fontWeight: FontWeight.bold,
                            color: isItemLate ? Colors.red : theme.textTheme.bodyMedium?.color
                          ),
                        ),
                     ),
                     title: Text("Dette ajoutée le ${date != null ? DateFormat('MMMM').format(date) : ''}", style: const TextStyle(fontSize: 14)),
                     trailing: Text(
                       "${item['amount']} $_currency", 
                       style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)
                     ),
                   ),
                 );
               },
             ),
             
             // 2. ADD & HISTORY Actions
             Padding(
               padding: const EdgeInsets.all(16),
               child: Row(
                 mainAxisAlignment: MainAxisAlignment.spaceBetween,
                 children: [
                   TextButton.icon(
                     onPressed: () => setState(() => _showHistory = !_showHistory),
                     icon: Icon(_showHistory ? Icons.keyboard_arrow_up : Icons.history, size: 16),
                     label: Text(_showHistory ? "Masquer historique" : "Voir historique"),
                     style: TextButton.styleFrom(foregroundColor: theme.hintColor),
                   ),
                   FloatingActionButton.small(
                     onPressed: () => _addTransaction(blockService),
                     backgroundColor: theme.canvasColor,
                     foregroundColor: theme.textTheme.bodyLarge?.color,
                     elevation: 0,
                     shape: CircleBorder(side: BorderSide(color: theme.dividerColor)),
                     child: const Icon(Icons.add),
                   ),
                 ],
               ),
             ),

             // 3. HISTORY SECTION
             if (_showHistory && historyTxs.isNotEmpty)
               Container(
                 color: theme.dividerColor.withOpacity(0.05),
                 child: ListView.builder(
                   shrinkWrap: true,
                   physics: const NeverScrollableScrollPhysics(),
                   itemCount: historyTxs.length,
                   itemBuilder: (ctx, idx) {
                     final item = historyTxs[idx];
                     return ListTile(
                       dense: true,
                       leading: const Icon(Icons.check_circle_outline, size: 16, color: Colors.grey),
                       title: Text("Réglé le ${item['date'] ?? '?'}", style: const TextStyle(decoration: TextDecoration.lineThrough, color: Colors.grey)),
                       trailing: Text(
                         "${item['amount']} $_currency",
                         style: const TextStyle(decoration: TextDecoration.lineThrough, color: Colors.grey),
                       ),
                       onTap: () => _toggleTxPaid(item, blockService), // Undo payment
                     );
                   },
                 ),
               ),
             // 4. FOOTER (Delete Person)
             Padding(
               padding: const EdgeInsets.only(top: 16, bottom: 8),
               child: Center(
                 child: TextButton(
                    onPressed: () => _deleteBlock(blockService),
                    style: TextButton.styleFrom(
                      foregroundColor: _urgentRed,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.delete_forever_outlined, size: 18),
                        const SizedBox(width: 8),
                        Text("Supprimer la fiche ${_getDisplayName()}", style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                 ),
               ),
             ),
          ],
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final bool isPrimary;

  const _ActionButton({required this.icon, required this.label, required this.onTap, this.color, this.isPrimary = false});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isPrimary ? color?.withOpacity(0.1) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: isPrimary ? null : Border.all(color: Colors.grey.withOpacity(0.2)),
        ),
        child: Column(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}
