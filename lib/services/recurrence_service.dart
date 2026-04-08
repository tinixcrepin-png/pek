import 'dart:math';
import '../models/block_model.dart';

class RecurrenceService {
  /// Normalise une DateTime à minuit (00:00:00) du même jour.
  static DateTime startOfDay(DateTime dt) {
    return DateTime(dt.year, dt.month, dt.day);
  }

  /// Calcule la prochaine occurrence à partir de [from].
  /// Précondition : [item.recurrenceType] est non-null.
  static DateTime computeNextOccurrence(ChecklistItem item, DateTime from) {
    switch (item.recurrenceType) {
      case RecurrenceType.daily:
        return startOfDay(from.add(const Duration(days: 1)));

      case RecurrenceType.interval:
        final n = max(1, item.intervalValue ?? 1);
        return startOfDay(from.add(Duration(days: n)));

      case RecurrenceType.weekly:
        final days = item.weekDays ?? [];
        if (days.isEmpty) {
          // Fallback : retourne demain si weekDays est vide (données corrompues)
          return startOfDay(from.add(const Duration(days: 1)));
        }
        DateTime candidate = startOfDay(from.add(const Duration(days: 1)));
        for (int i = 0; i < 7; i++) {
          if (days.contains(candidate.weekday)) {
            return candidate;
          }
          candidate = candidate.add(const Duration(days: 1));
        }
        // Fallback (ne devrait pas arriver si weekDays est valide)
        return startOfDay(from.add(const Duration(days: 1)));

      case RecurrenceType.monthly:
        int year = from.year;
        int month = from.month + 1;
        if (month > 12) {
          month = 1;
          year += 1;
        }
        return startOfDay(DateTime(year, month, from.day));

      case null:
        // Précondition non respectée — retourne demain par défaut
        return startOfDay(from.add(const Duration(days: 1)));
    }
  }

  /// Retourne le label d'affichage compact pour la récurrence de [item].
  /// Précondition : [item.recurrenceType] est non-null.
  static String formatLabel(ChecklistItem item) {
    switch (item.recurrenceType) {
      case RecurrenceType.daily:
        return 'Quotidien';

      case RecurrenceType.interval:
        final n = item.intervalValue ?? 1;
        return 'J+$n';

      case RecurrenceType.weekly:
        const dayNames = {
          1: 'Lun',
          2: 'Mar',
          3: 'Mer',
          4: 'Jeu',
          5: 'Ven',
          6: 'Sam',
          7: 'Dim',
        };
        final days = List<int>.from(item.weekDays ?? [])..sort();
        if (days.isEmpty) return 'Hebdo';
        return days.map((d) => dayNames[d] ?? '').where((s) => s.isNotEmpty).join(', ');

      case RecurrenceType.monthly:
        return 'Mensuel';

      case null:
        return '';
    }
  }
}
