import 'dart:io';

void main() {
  final f = File('analysis2_ascii.txt');
  if (!f.existsSync()) return;
  final lines = f.readAsLinesSync();
  
  for (var line in lines) {
     if (line.contains("error -") && line.contains("secure_folder_")) {
        print(line.trim());
     }
  }
}
