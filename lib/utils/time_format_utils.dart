/// Intelligent time formatting utility.
/// Returns structured data: number, unit, progress gauge value.
///
/// [isFullText] = false → Short (Tile): "35 min", "2 H", "3 Mois"
/// [isFullText] = true  → Long (Immersion): "35 Minutes", "2 Heures", "3 Mois"
({String number, String unit, double progress}) getFormattedDuration(
  Duration diff, {
  bool isFullText = false,
}) {
  final totalMinutes = diff.inMinutes;
  final totalHours = diff.inHours;
  final totalDays = diff.inDays;

  // ── ANNÉES ──
  if (totalDays >= 365) {
    final years = (totalDays / 365).round();
    final unit = years == 1 ? 'An' : 'Ans';
    return (number: '$years', unit: unit, progress: 0.05);
  }

  // ── MOIS (> 30 jours) ──
  if (totalDays > 30) {
    final months = (totalDays / 30).round();
    return (number: '$months', unit: 'Mois', progress: 0.1);
  }

  // ── SEMAINES (7-30 jours) — only in full text ──
  // We skip "Sem" to keep J/Jours which is more concrete per spec

  // ── JOURS (2-30) ──
  if (totalDays >= 2) {
    final unit = isFullText ? (totalDays == 1 ? 'Jour' : 'Jours') : 'J';
    return (number: '$totalDays', unit: unit, progress: 0.5);
  }

  // ── 1 JOUR (24-47h) ──
  if (totalHours >= 24) {
    final unit = isFullText ? 'Jour' : 'J';
    return (number: '1', unit: unit, progress: 0.75);
  }

  // ── HEURES (1-23h) ──
  if (totalHours >= 1) {
    final unit = isFullText
        ? (totalHours == 1 ? 'Heure' : 'Heures')
        : 'H';
    return (number: '$totalHours', unit: unit, progress: 1.0);
  }

  // ── MINUTES (< 60min) ──
  final mins = totalMinutes < 1 ? 1 : totalMinutes;
  final unit = isFullText
      ? (mins == 1 ? 'Minute' : 'Minutes')
      : 'min';
  return (number: '$mins', unit: unit, progress: 1.0);
}

/// Convenience: returns "Dans X Unit" for delay chips
String getDelayChipText(Duration diff) {
  final fmt = getFormattedDuration(diff, isFullText: true);
  return 'Dans ${fmt.number} ${fmt.unit}';
}
