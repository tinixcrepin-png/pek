import 'dart:io';

void main() {
  final f = File('analysis_ascii.txt');
  if (!f.existsSync()) return;
  final lines = f.readAsLinesSync();
  final methods = <String>{};
  
  final rMethod = RegExp(r"method '([^']+)' isn't defined");
  final rGetter = RegExp(r"getter '([^']+)' isn't defined");
  
  for (var line in lines) {
     if (line.contains("isn't defined for the type 'BlockService'")) {
        final m1 = rMethod.firstMatch(line);
        if (m1 != null) methods.add(m1.group(1)!);
        
        final m2 = rGetter.firstMatch(line);
        if (m2 != null) methods.add(m2.group(1)!);
     }
  }
  
  print("MISSING METODS:");
  for (var m in methods.toList()..sort()) {
     print("- $m");
  }
}
