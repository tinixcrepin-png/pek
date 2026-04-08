# Implementation Plan: Recurring Tasks

## Overview

Extend `ChecklistItem` with recurrence fields, implement `RecurrenceService` for next-occurrence computation and label formatting, update `BlockService` for recurrence-aware toggling and startup reset, and wire the UI via `RecurrencePickerSheet` and `ChecklistModuleWidget`.

## Tasks

- [x] 1. Extend the data model with recurrence fields
  - Add `RecurrenceType` enum with `@HiveType(typeId: 10)` and four `@HiveField` values (`daily`, `interval`, `weekly`, `monthly`) in `lib/models/block_model.dart`
  - Add four new `@HiveField` entries to `ChecklistItem`: `recurrenceType` (field 4), `intervalValue` (field 5), `weekDays` (field 6), `nextOccurrence` (field 7)
  - Update the `ChecklistItem` constructor and all call-sites in `block_service.dart` that reconstruct `ChecklistItem` to pass the new nullable fields through
  - Manually update `lib/models/block_model.g.dart` to include the `RecurrenceTypeAdapter` and the four new fields in `ChecklistItemAdapter` (or run `flutter pub run build_runner build --delete-conflicting-outputs`)
  - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 9.3_

- [ ] 2. Implement RecurrenceService
  - [x] 2.1 Create `lib/services/recurrence_service.dart` with `computeNextOccurrence` and `formatLabel`
    - Implement `startOfDay` helper (normalise to midnight)
    - Implement `computeNextOccurrence(ChecklistItem item, DateTime from)` covering all four `RecurrenceType` cases per the pseudocode in the design; apply `max(1, intervalValue)` guard for corrupted data
    - Implement `formatLabel(ChecklistItem item)` returning `"Quotidien"`, `"J+{n}"`, abbreviated weekday list, or `"Mensuel"`
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.7, 3.1, 3.2, 3.3, 3.4_

  - [ ]* 2.2 Write property test for nextOccurrence always in the future (Property 1)
    - **Property 1: nextOccurrence est toujours dans le futur**
    - **Validates: Requirements 2.5**

  - [ ]* 2.3 Write property test for nextOccurrence normalized to midnight (Property 2)
    - **Property 2: nextOccurrence est normalisé à minuit**
    - **Validates: Requirements 2.6**

  - [ ]* 2.4 Write property test for interval exact computation (Property 3)
    - **Property 3: Calcul exact pour le type interval**
    - **Validates: Requirements 2.2**

  - [ ]* 2.5 Write property test for weekly day membership (Property 4)
    - **Property 4: Le jour retourné pour weekly appartient à weekDays**
    - **Validates: Requirements 2.3**

  - [ ]* 2.6 Write property test for formatLabel non-empty (Property 5)
    - **Property 5: formatLabel retourne toujours une chaîne non-vide**
    - **Validates: Requirements 3.5**

  - [ ]* 2.7 Write property test for formatLabel interval format (Property 6)
    - **Property 6: formatLabel pour interval suit le format "J+n"**
    - **Validates: Requirements 3.2**

- [x] 3. Checkpoint — Ensure all RecurrenceService tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [ ] 4. Update BlockService — recurrence-aware toggle and setChecklistRecurrence
  - [x] 4.1 Modify `toggleChecklistItem` in `lib/services/block_service.dart`
    - When toggling to checked and `recurrenceType != null`: call `RecurrenceService.computeNextOccurrence` and persist `isChecked=true` + `nextOccurrence`
    - When toggling to unchecked: persist `isChecked=false` + `nextOccurrence=null` regardless of recurrence
    - When toggling to checked and `recurrenceType == null`: toggle `isChecked` without touching `nextOccurrence`
    - Preserve all existing fields (`isDaily`, `intervalValue`, `weekDays`, etc.) in the reconstructed `ChecklistItem`
    - _Requirements: 4.1, 4.2, 4.3, 4.4_

  - [ ]* 4.2 Write property test for toggle sets nextOccurrence (Property 7)
    - **Property 7: Cochage d'un item récurrent calcule nextOccurrence**
    - **Validates: Requirements 4.1**

  - [ ]* 4.3 Write property test for uncheck clears nextOccurrence (Property 8)
    - **Property 8: Décochage efface toujours nextOccurrence**
    - **Validates: Requirements 4.2**

  - [x] 4.4 Add `setChecklistRecurrence` method to `BlockService`
    - Signature: `Future<void> setChecklistRecurrence(String blockId, String itemId, RecurrenceType? type, {int? intervalValue, List<int>? weekDays})`
    - When `type == null`: clear `recurrenceType`, `intervalValue`, `weekDays`, and `nextOccurrence` for the item
    - When `type != null`: set the fields accordingly; do not modify `isChecked` or `nextOccurrence` here
    - Persist to Hive and call `notifyListeners()`
    - _Requirements: 7.6, 7.7, 9.1_

  - [ ]* 4.5 Write property test for clearing recurrence clears all fields (Property 12)
    - **Property 12: Suppression de la récurrence efface tous les champs associés**
    - **Validates: Requirements 7.7**

- [ ] 5. Update BlockService — resetRecurringTasks
  - [x] 5.1 Rename/extend `resetDailyTasks` to `resetRecurringTasks` in `lib/services/block_service.dart`
    - Iterate all blocks; for each `ChecklistItem` where `isChecked == true && nextOccurrence != null && now >= nextOccurrence`: set `isChecked=false`, `nextOccurrence=null`
    - Keep existing `isDaily` logic for items where `isDaily == true && recurrenceType == null` (backward compatibility)
    - Only call `hive.put` and `notifyListeners()` for blocks that were actually modified
    - Update the call-site in app init to call `resetRecurringTasks()` instead of `resetDailyTasks()`
    - _Requirements: 6.1, 6.2, 6.3, 6.4, 6.5, 8.1, 8.2, 9.2_

  - [ ]* 5.2 Write property test for reset resets due items (Property 10)
    - **Property 10: resetRecurringTasks réinitialise les items échus**
    - **Validates: Requirements 6.2**

  - [ ]* 5.3 Write property test for reset leaves non-due items unchanged (Property 11)
    - **Property 11: resetRecurringTasks ne modifie pas les items non-échus**
    - **Validates: Requirements 6.4**

- [x] 6. Checkpoint — Ensure all BlockService tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [x] 7. Create RecurrencePickerSheet widget
  - Create `lib/widgets/modules/recurrence_picker_sheet.dart` as a `StatefulWidget`
  - Display five `ChoiceChip` options: Aucune, Quotidien, Tous les X jours, Hebdomadaire, Mensuel
  - For `interval`: show a numeric row/spinner for `intervalValue` in range [1..30]
  - For `weekly`: show 7 toggleable day buttons (Lun–Dim) supporting multi-selection
  - Disable the save button when `recurrenceType == weekly` and no day is selected
  - On confirm: call `BlockService.setChecklistRecurrence` with the selected values, then `Navigator.pop`
  - Accept `item`, `accentColor`, and `blockId` as constructor parameters
  - _Requirements: 7.1, 7.2, 7.3, 7.4, 7.5, 7.6_

- [ ] 8. Update ChecklistModuleWidget — visibility filter and recurrence label
  - [x] 8.1 Add visibility filter in `lib/widgets/modules/checklist_module_widget.dart`
    - Compute `_visibleItems` from `widget.items`: exclude items where `isChecked == true && nextOccurrence != null && now < nextOccurrence`
    - Use `_visibleItems` instead of `widget.items` when splitting into `activeItems` / `doneItems`
    - _Requirements: 5.1, 5.2, 5.3_

  - [ ]* 8.2 Write property test for visibility filter (Property 9)
    - **Property 9: Filtre de visibilité — items récurrents cochés masqués jusqu'à nextOccurrence**
    - **Validates: Requirements 5.1, 5.2, 5.3**

  - [x] 8.3 Display recurrence label on active items
    - In `_buildItem`, below the `TextField` (or as a subtitle), show `RecurrenceService.formatLabel(item)` in a small muted text widget when `item.recurrenceType != null`
    - Use `LucideIcons.repeat` icon alongside the label for visual clarity
    - _Requirements: 3.1, 3.2, 3.3, 3.4_

  - [ ] 8.4 Wire RecurrencePickerSheet into `_showItemOptions`
    - Replace the existing `SwitchListTile` "Tâche Quotidienne" with a `ListTile` that opens `RecurrencePickerSheet` via `showModalBottomSheet`
    - Pass `item`, `blockId`, and `accentColor` to the sheet
    - _Requirements: 7.1, 8.3_

- [ ] 9. Final checkpoint — Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for faster MVP
- The `block_model.g.dart` update (task 1) is a prerequisite for all other tasks — do it first
- `RecurrenceType` uses `typeId: 10`; verify no other Hive adapter in the project uses that ID before writing
- The `isDaily` backward-compatibility path (Requirement 8) must not be removed — only extended
- Property tests can use manual generators since there is no dedicated PBT library for Dart; generate a range of representative `DateTime` and `ChecklistItem` values in a loop
