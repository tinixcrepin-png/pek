import 'dart:io';

void main() {
  final f = File('analysis2_ascii.txt');
  if (!f.existsSync()) return;
  final lines = f.readAsLinesSync();
  
  print("ALL ERRORS:");
  for (var line in lines) {
     if (line.contains("error -")) {
        // limit characters to avoid garbled
        print(line.substring(0, line.length > 200 ? 200 : line.length).trim());
     }
  }
}
