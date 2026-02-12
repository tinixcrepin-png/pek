import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' hide Block;
import 'package:provider/provider.dart';
import 'dart:convert';
import '../models/block_model.dart';
import '../services/block_service.dart';
import 'finance_item_tile.dart'; // Nouveau design
import 'package:intl/intl.dart';

/// Module "Dettes" - Ce que JE dois aux autres
/// Approche : Responsabilité, urgence de payer
/// Couleur : Rouge (urgence)
class DebtsModuleWidget extends StatelessWidget {
  final Block block;
  final Function(String, String) onUpdateContent;

  const DebtsModuleWidget({
    Key? key,
    required this.block,
    required this.onUpdateContent,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final blockService = Provider.of<BlockService>(context);
    final accentColor = Color(block.accentColor ?? 0xFFEF5350);
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Title Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Row(
            children: [
              Icon(Icons.account_balance_wallet_outlined, color: accentColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Mes Dettes",
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add_circle_outline, size: 28),
                onPressed: () => _showAddPersonDialog(context, blockService),
                tooltip: "Ajouter une dette",
              ),
            ],
          ),
        ),
        
        // List of People (sorted by due date - most urgent first)
        FutureBuilder<List<Block>>(
          future: blockService.getChildren(block.id),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const SizedBox();
            
            final people = snapshot.data!;
            if (people.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(32.0),
                child: Center(
                  child: Text(
                    "Aucune dette pour le moment.\nAjoutez une personne à qui vous devez de l'argent.",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey[500]),
                  ),
                ),
              );
            }

            return ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: people.length,
              itemBuilder: (context, index) {
                // Utilisation du nouveau design épuré
                return FinanceItemTile(block: people[index], isDebtMode: true);
              },
            );
          },
        ),
      ],
    );
  }

  void _showAddPersonDialog(BuildContext context, BlockService service) {
    final TextEditingController nameController = TextEditingController();
    final TextEditingController amountController = TextEditingController();
    final TextEditingController phoneController = TextEditingController();
    DateTime selectedDate = DateTime.now().add(const Duration(days: 30));
    bool showPhone = false;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final theme = Theme.of(context);
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. AMOUNT (HERO)
                TextField(
                  controller: amountController,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 40, fontWeight: FontWeight.bold, color: theme.textTheme.bodyLarge?.color),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    hintText: "0.00",
                    suffixText: "\$",
                    border: InputBorder.none,
                    hintStyle: TextStyle(color: theme.hintColor.withOpacity(0.3)),
                  ),
                  autofocus: true,
                ),
                
                // 2. NAME (Simple stroke)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: theme.canvasColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: nameController,
                    textAlign: TextAlign.center,
                    decoration: InputDecoration(
                      hintText: "Nom de la personne",
                      border: InputBorder.none,
                      hintStyle: TextStyle(fontStyle: FontStyle.italic, color: theme.hintColor),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // 3. DATE & PHONE TOGGLES
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Date Chip
                      InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: selectedDate,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
                          );
                          if (picked != null) setState(() => selectedDate = picked);
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            border: Border.all(color: theme.dividerColor),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.calendar_today, size: 14, color: theme.hintColor),
                              const SizedBox(width: 6),
                              Text(
                                "Échéance: ${DateFormat('dd/MM').format(selectedDate)}",
                                style: TextStyle(fontSize: 12, color: theme.textTheme.bodyMedium?.color),
                              ),
                            ],
                          ),
                        ),
                      ),
                      
                      const SizedBox(width: 8),

                      // Phone Chip (Toggle)
                      if (!showPhone)
                        InkWell(
                          onTap: () => setState(() => showPhone = true),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              border: Border.all(color: theme.dividerColor),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.phone, size: 14, color: theme.hintColor),
                          ),
                        ),
                    ],
                  ),
                ),
                
                // Phone Input (Visible only if toggled)
                if (showPhone) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: phoneController,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      hintText: "Numéro de téléphone",
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      border: UnderlineInputBorder(borderSide: BorderSide(color: theme.dividerColor)),
                    ),
                  ),
                ],

                const SizedBox(height: 24),

                // 4. ACTION
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      if (nameController.text.isNotEmpty && amountController.text.isNotEmpty) {
                        final amount = double.tryParse(amountController.text.replaceAll(',', '.')) ?? 0.0;
                         service.createPersonWithParent(
                           name: nameController.text,
                           parentId: block.id,
                           phone: phoneController.text.isEmpty ? null : phoneController.text,
                           initialAmount: amount,
                           initialDueDate: selectedDate,
                         );
                         Navigator.pop(context);
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.brightness == Brightness.dark ? Colors.white : Colors.black,
                      foregroundColor: theme.brightness == Brightness.dark ? Colors.black : Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 0,
                    ),
                    child: const Text("Valider", style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}// Classes DebtPersonCard et DebtLineWidget supprimées (remplacées par FinanceItemTile)
