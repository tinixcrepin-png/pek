# Requirements Document

## Introduction

Ce document décrit les exigences fonctionnelles pour les tâches récurrentes configurables dans le module Checklist de l'application. La fonctionnalité permet à chaque `ChecklistItem` d'avoir une fréquence de répétition configurable (quotidien, intervalle en jours, hebdomadaire, mensuel). Lorsqu'une tâche récurrente est cochée, elle disparaît de la vue et réapparaît automatiquement à la prochaine occurrence calculée, sans jamais être supprimée. Cette fonctionnalité étend la logique `isDaily` existante tout en maintenant la compatibilité ascendante.

## Glossary

- **ChecklistItem**: Un item individuel dans une checklist, persisté via Hive (typeId: 2).
- **RecurrenceType**: Enum Hive (typeId: 10) représentant le type de récurrence : `daily`, `interval`, `weekly`, `monthly`.
- **RecurrenceService**: Service statique sans état responsable du calcul de la prochaine occurrence et du formatage des labels.
- **BlockService**: Service Provider gérant la persistance et la logique métier des `Block` et de leurs `ChecklistItem`.
- **RecurrencePickerSheet**: Bottom sheet Flutter permettant à l'utilisateur de configurer la récurrence d'un item.
- **ChecklistModuleWidget**: Widget Flutter affichant la liste des items d'une checklist.
- **nextOccurrence**: Champ `DateTime?` d'un `ChecklistItem` indiquant la prochaine date à laquelle l'item doit réapparaître.
- **intervalValue**: Nombre de jours entre deux occurrences pour le type `interval` (1–365).
- **weekDays**: Liste d'entiers (1=Lundi, 7=Dimanche) indiquant les jours actifs pour le type `weekly`.
- **startOfDay**: Normalisation d'une `DateTime` à minuit (00:00:00) du jour concerné.
- **resetRecurringTasks**: Méthode de `BlockService` appelée au démarrage de l'app pour réinitialiser les items dont `nextOccurrence <= now`.

---

## Requirements

### Requirement 1 : Modèle de données de récurrence

**User Story:** As a developer, I want the `ChecklistItem` model to store recurrence configuration, so that recurrence settings are persisted across app restarts.

#### Acceptance Criteria

1. THE `ChecklistItem` SHALL expose a nullable `recurrenceType` field of type `RecurrenceType` (HiveField 4).
2. THE `ChecklistItem` SHALL expose a nullable `intervalValue` field of type `int` (HiveField 5), used when `recurrenceType == interval`.
3. THE `ChecklistItem` SHALL expose a nullable `weekDays` field of type `List<int>` (HiveField 6), used when `recurrenceType == weekly`.
4. THE `ChecklistItem` SHALL expose a nullable `nextOccurrence` field of type `DateTime` (HiveField 7).
5. THE `ChecklistItem` SHALL preserve the existing `isDaily` field (HiveField 3) for backward compatibility.
6. WHEN `recurrenceType == interval`, THE `ChecklistItem` SHALL require `intervalValue` to be between 1 and 365 inclusive.
7. WHEN `recurrenceType == weekly`, THE `ChecklistItem` SHALL require `weekDays` to contain at least one element with values in the range [1..7].

---

### Requirement 2 : Calcul de la prochaine occurrence

**User Story:** As a user, I want recurring tasks to reappear at the correct date, so that my schedule is respected automatically.

#### Acceptance Criteria

1. WHEN `recurrenceType == daily`, THE `RecurrenceService` SHALL return `startOfDay(from + 1 day)` as the next occurrence.
2. WHEN `recurrenceType == interval`, THE `RecurrenceService` SHALL return `startOfDay(from + intervalValue days)` as the next occurrence.
3. WHEN `recurrenceType == weekly`, THE `RecurrenceService` SHALL return the `startOfDay` of the nearest future day whose weekday is in `weekDays`, starting from `from + 1 day`.
4. WHEN `recurrenceType == monthly`, THE `RecurrenceService` SHALL return `startOfDay` of the same day number in the following month.
5. FOR ALL valid `ChecklistItem` with a non-null `recurrenceType` and any `from` date, THE `RecurrenceService` SHALL return a `nextOccurrence` strictly greater than `from`.
6. FOR ALL valid `ChecklistItem`, THE `RecurrenceService` SHALL return a `nextOccurrence` normalized to midnight (startOfDay).
7. IF `intervalValue` is zero or negative due to data corruption, THEN THE `RecurrenceService` SHALL use `max(1, intervalValue)` and return at minimum `startOfDay(from + 1 day)`.

---

### Requirement 3 : Formatage du label de récurrence

**User Story:** As a user, I want to see a compact label indicating the recurrence of a task, so that I can quickly understand its schedule at a glance.

#### Acceptance Criteria

1. WHEN `recurrenceType == daily`, THE `RecurrenceService` SHALL return the label `"Quotidien"`.
2. WHEN `recurrenceType == interval`, THE `RecurrenceService` SHALL return a label of the form `"J+{intervalValue}"` (e.g., `"J+3"`).
3. WHEN `recurrenceType == weekly`, THE `RecurrenceService` SHALL return a label listing abbreviated day names separated by commas (e.g., `"Lun, Jeu"`).
4. WHEN `recurrenceType == monthly`, THE `RecurrenceService` SHALL return the label `"Mensuel"`.
5. FOR ALL `ChecklistItem` with a non-null `recurrenceType`, THE `RecurrenceService` SHALL return a non-empty string from `formatLabel`.

---

### Requirement 4 : Cochage d'une tâche récurrente

**User Story:** As a user, I want checking a recurring task to automatically schedule its next appearance, so that I don't have to manage it manually.

#### Acceptance Criteria

1. WHEN a user checks a `ChecklistItem` with a non-null `recurrenceType`, THE `BlockService` SHALL set `isChecked = true` and compute and persist `nextOccurrence` via `RecurrenceService.computeNextOccurrence`.
2. WHEN a user unchecks a `ChecklistItem` (regardless of recurrence), THE `BlockService` SHALL set `isChecked = false` and set `nextOccurrence = null`.
3. WHEN a user checks a `ChecklistItem` with `recurrenceType == null`, THE `BlockService` SHALL toggle `isChecked` without modifying `nextOccurrence`.
4. AFTER toggling a `ChecklistItem`, THE `BlockService` SHALL persist the updated item to Hive and call `notifyListeners()`.

---

### Requirement 5 : Visibilité des items dans le widget

**User Story:** As a user, I want checked recurring tasks to disappear from the list until their next occurrence, so that my active task list stays clean.

#### Acceptance Criteria

1. WHILE a `ChecklistItem` has `isChecked == true` AND `nextOccurrence != null` AND `now < nextOccurrence`, THE `ChecklistModuleWidget` SHALL exclude that item from the visible list.
2. WHILE a `ChecklistItem` has `isChecked == true` AND `nextOccurrence == null`, THE `ChecklistModuleWidget` SHALL display that item in the "Done" section.
3. WHILE a `ChecklistItem` has `isChecked == false`, THE `ChecklistModuleWidget` SHALL display that item in the active section regardless of `recurrenceType`.

---

### Requirement 6 : Réinitialisation au démarrage

**User Story:** As a user, I want recurring tasks to automatically reappear when their scheduled date has passed, so that I see them again without any manual action.

#### Acceptance Criteria

1. WHEN the app starts, THE `BlockService` SHALL call `resetRecurringTasks()` to process all persisted `ChecklistItem` entries.
2. WHEN `resetRecurringTasks` runs and a `ChecklistItem` has `isChecked == true` AND `nextOccurrence != null` AND `now >= nextOccurrence`, THE `BlockService` SHALL set `isChecked = false` and `nextOccurrence = null` for that item.
3. WHEN `resetRecurringTasks` runs and a `ChecklistItem` has `isDaily == true` AND `isChecked == true` AND `recurrenceType == null`, THE `BlockService` SHALL reset `isChecked = false` using the existing daily reset logic.
4. WHEN `resetRecurringTasks` runs and no item meets the reset criteria, THE `BlockService` SHALL leave all items unchanged.
5. AFTER `resetRecurringTasks` completes, THE `BlockService` SHALL call `notifyListeners()` only for blocks that were modified.

---

### Requirement 7 : Configuration de la récurrence via l'interface

**User Story:** As a user, I want to configure the recurrence of a checklist item through a dedicated UI, so that I can set up recurring tasks easily.

#### Acceptance Criteria

1. WHEN a user opens the options of a `ChecklistItem`, THE `ChecklistModuleWidget` SHALL display an option to configure recurrence via `RecurrencePickerSheet`.
2. WHEN `RecurrencePickerSheet` opens, THE `RecurrencePickerSheet` SHALL display at least the following choices: Aucune, Quotidien, Tous les X jours, Hebdomadaire, Mensuel.
3. WHEN the user selects `interval` in `RecurrencePickerSheet`, THE `RecurrencePickerSheet` SHALL display a numeric selector for `intervalValue` in the range [1..30].
4. WHEN the user selects `weekly` in `RecurrencePickerSheet`, THE `RecurrencePickerSheet` SHALL display 7 toggleable day buttons (Lun–Dim) allowing multi-selection.
5. WHILE `recurrenceType == weekly` AND no day is selected, THE `RecurrencePickerSheet` SHALL disable the save button.
6. WHEN the user confirms the configuration, THE `RecurrencePickerSheet` SHALL call `BlockService.setChecklistRecurrence` with the selected type, `intervalValue`, and `weekDays`.
7. WHEN `BlockService.setChecklistRecurrence` is called with `recurrenceType == null`, THE `BlockService` SHALL clear the recurrence fields (`recurrenceType`, `intervalValue`, `weekDays`, `nextOccurrence`) for that item.

---

### Requirement 8 : Compatibilité ascendante avec isDaily

**User Story:** As a developer, I want existing `isDaily` items to continue working without migration, so that no data is lost when the feature is deployed.

#### Acceptance Criteria

1. WHILE a `ChecklistItem` has `isDaily == true` AND `recurrenceType == null`, THE `BlockService` SHALL continue to apply the existing daily reset logic for that item.
2. THE `BlockService` SHALL NOT require a data migration for existing `isDaily` items when the recurring-tasks feature is deployed.
3. WHEN a user explicitly sets `recurrenceType == daily` on an item that previously had `isDaily == true`, THE `BlockService` SHALL treat the item as a standard `daily` recurring item going forward.

---

### Requirement 9 : Persistance et intégrité des données

**User Story:** As a developer, I want recurrence data to be reliably persisted and recovered, so that the app behaves correctly even after restarts or data corruption.

#### Acceptance Criteria

1. WHEN recurrence fields are modified, THE `BlockService` SHALL persist the updated `ChecklistItem` to Hive before calling `notifyListeners()`.
2. IF a `ChecklistItem` has `nextOccurrence` in the past AND `isChecked == true` due to data corruption, THEN THE `BlockService` SHALL detect and reset it during the next `resetRecurringTasks` call.
3. THE `ChecklistItem` Hive adapter SHALL be regenerated via `build_runner` to include the four new HiveFields (4–7) without breaking existing stored data.
