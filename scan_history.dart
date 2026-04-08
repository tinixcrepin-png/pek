import 'dart:io';
import 'dart:async';

void main() async {
  final appData = Platform.environment['APPDATA']; // Roaming
  final localAppData = Platform.environment['LOCALAPPDATA']; // Local
  if (appData == null || localAppData == null) return;
  
  final dirs = [
     '$appData/JetBrains',
     '$localAppData/Google/AndroidStudio2024.1', // Just guessing some standard paths or just 'Google'
     '$localAppData/Google/AndroidStudio2024.2',
     '$localAppData/Google/AndroidStudio2023.3',
  ];
  
  List<File> candidates = [];
  
  for (var path in dirs) {
     final d = Directory(path);
     if (!d.existsSync()) continue;
     print("Scanning $path");
     
     await for (var entity in d.list(recursive: true, followLinks: false).handleError((e) => print('Error: $e'))) {
        if (entity is File) {
           final stat = entity.statSync();
           if (stat.size > 30000 && stat.size < 350000) {
              try {
                 final content = await entity.readAsString();
                 if (content.contains('class BlockService extends ChangeNotifier') && 
                     content.contains('getStrictModules')) {
                    candidates.add(entity);
                 }
              } catch (_) {}
           }
        }
     }
  }
  
  candidates.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
  
  for (var c in candidates) {
     print(c.path + " - " + c.lastModifiedSync().toString() + " - " + c.lengthSync().toString());
  }
  print("DONE SCANNING");
}
