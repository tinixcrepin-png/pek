import 'dart:io';

void main() {
  final brainDir = Directory(r'C:\Users\PC\.gemini\antigravity\brain');
  if (!brainDir.existsSync()) return;
  
  // Find all overview.txt files
  final logs = brainDir.listSync(recursive: true)
     .where((e) => e.path.endsWith('overview.txt') && e.statSync().size > 10000)
     .toList();
     
  logs.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
  
  for (var log in logs) {
     print(log.path + " - " + log.statSync().modified.toString() + " - " + (log.statSync().size / 1024).toStringAsFixed(1) + " KB");
  }
}
