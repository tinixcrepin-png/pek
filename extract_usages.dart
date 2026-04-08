import 'dart:io';

void main() {
  final methods = '''
addFilesToSample
box
cleanText
completeRecurringBlock
createIdeaFolder
createSample
deleteIdeaFolder
disablePruningMode
dismissReminder
foldersBox
getBlockSync
getGlobalAgenda
getIdeaFolders
getMasterKeyForBlock
getOrganicRootChildren
getPlainText
getReminders
getStrictModules
getUnlockedMasterKey
isFolderUnlocked
isInGracePeriod
isPruningMode
lockFolder
parseReminders
removeBlockRecurrence
removeMediaFromSample
reorderRootOrganic
requireManualValidation
searchOmni
setBlockRecurrence
setChecklistRecurrence
toggleIdeaFolderPin
togglePruningMode
toggleShowcase
unlockFolder
unlockFolderByGrace
unlockFolderWithWords
updateIdeaFolder
updateIdeaStatus
validateAndSeal
  '''.trim().split('\n').map((e) => e.trim()).toList();
  
  final d = Directory('lib');
  Map<String, List<String>> usages = {};
  
  for (var f in d.listSync(recursive: true)) {
     if (f is File && f.path.endsWith('.dart') && !f.path.contains('block_service.dart')) {
        final lines = f.readAsLinesSync();
        for (int i = 0; i < lines.length; i++) {
           for (var m in methods) {
              if (lines[i].contains(m)) {
                 usages.putIfAbsent(m, () => []);
                 // grab surrounding lines
                 final snippet = lines.sublist((i-2 >= 0 ? i-2 : 0), (i+3 < lines.length ? i+3 : lines.length)).join('\n');
                 usages[m]!.add('--in ${f.path}:\n$snippet\n---');
              }
           }
        }
     }
  }
  
  final out = File('missing_usages.txt');
  var buffer = StringBuffer();
  for (var entry in usages.entries) {
     buffer.writeln('=======================');
     buffer.writeln('METHOD: ${entry.key}');
     for (var u in entry.value) {
        buffer.writeln(u);
     }
  }
  out.writeAsStringSync(buffer.toString());
}
