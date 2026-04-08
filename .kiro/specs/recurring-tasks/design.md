# Design Document: Tâches Récurrentes Configurables

## Overview

Ce document décrit l'implémentation des tâches récurrentes dans le module Checklist des Pensées. L'objectif est de permettre à chaque `ChecklistItem` d'avoir une fréquence de répétition configurable (quotidien, intervalle en jours, hebdomadaire, mensuel), de sorte que lorsqu'une tâche est cochée, elle disparaît de la vue et réapparaît automatiquement à la prochaine occurrence calculée — sans jamais être supprimée.

Cette fonctionnalité s'appuie sur le modèle Hive existant (`ChecklistItem`, `typeId: 2`), le service `BlockService`, et le widget `ChecklistModuleWidget`. Elle étend la logique `isDaily` déjà en place en la remplaçant par un système plus expressif.

---

## Architecture

```mermaid
graph TD
    A[ChecklistModuleWidget] -->|toggle| B[BlockService.toggleChecklistItem]
    A -->|configure| C[RecurrencePickerSheet]
    B -->|calcule nextOccurrence| D[RecurrenceService]
    D -->|retourne DateTime| B
    B -->|persiste| E[Hive Box - ChecklistItem]
    F[BlockService.resetRecurringTasks] -->|appelé au démarrage| E
    F -->|compare now >= nextOccurrence| E
    E -->|filtre visible| A
```

---

## Sequence Diagrams

### Cocher une tâche récurrente

```mermaid
sequenceDiagram
    participant U as Utilisateur
    participant W as ChecklistModuleWidget
    participant S as BlockService
    participant R as RecurrenceService
    participant H as Hive

    U->>W: Tap sur checkbox
    W->>S: toggleChecklistItem(blockId, itemId)
    S->>S: item.recurrenceType != null ?
    alt Tâche récurrente
        S->>R: computeNextOccurrence(item, now)
        R-->>S: nextOccurrence: DateTime
        S->>H: persist(isChecked=true, nextOccurrence)
        S-->>W: notifyListeners()
        W->>W: filtre items où isChecked && nextOccurrence > now → masqués
    else Tâche normale
        S->>H: persist(isChecked=!isChecked)
        S-->>W: notifyListeners()
    end
```

### Reset au démarrage de l'app

```mermaid
sequenceDiagram
    participant App as App Init
    participant S as BlockService
    participant H as Hive

    App->>S: resetRecurringTasks()
    S->>H: itère tous les blocks
    loop Chaque ChecklistItem
        S->>S: item.isChecked && item.nextOccurrence != null
        S->>S: now >= item.nextOccurrence ?
        alt Oui → réapparition
            S->>H: persist(isChecked=false, nextOccurrence=null)
        end
    end
    S-->>App: done
```

---

## Components and Interfaces

### RecurrenceType (Enum Hive)

**Purpose**: Représente le type de récurrence d'un item.

```dart
@HiveType(typeId: 10)
enum RecurrenceType {
  @HiveField(0)
  daily,       // Tous les jours
  @HiveField(1)
  interval,    // Tous les X jours
  @HiveField(2)
  weekly,      // Certains jours de la semaine
  @HiveField(3)
  monthly,     // Même jour chaque mois
}
```

### ChecklistItem (modèle étendu)

**Purpose**: Modèle Hive persisté pour chaque item de checklist.

```dart
@HiveType(typeId: 2)
class ChecklistItem {
  @HiveField(0) String id;
  @HiveField(1) String text;
  @HiveField(2) bool isChecked;
  @HiveField(3) bool isDaily;           // Conservé pour compatibilité
  @HiveField(4) RecurrenceType? recurrenceType;  // Nouveau
  @HiveField(5) int? intervalValue;              // Nouveau (nb jours pour interval)
  @HiveField(6) List<int>? weekDays;             // Nouveau (1=Lun..7=Dim pour weekly)
  @HiveField(7) DateTime? nextOccurrence;        // Nouveau
}
```

**Règle de visibilité** :
- Un item est visible si : `!isChecked || (nextOccurrence != null && now >= nextOccurrence)`
- Un item récurrent coché est masqué jusqu'à `nextOccurrence`

### RecurrenceService

**Purpose**: Calcul pur de la prochaine occurrence, sans état.

```dart
class RecurrenceService {
  /// Calcule la prochaine occurrence à partir de [from]
  static DateTime computeNextOccurrence(ChecklistItem item, DateTime from);

  /// Retourne le label d'affichage compact (ex: "J+2", "Lun, Jeu", "Mensuel")
  static String formatLabel(ChecklistItem item);
}
```

### BlockService (méthodes ajoutées/modifiées)

```dart
// Modifié : gère la récurrence lors du cochage
Future<void> toggleChecklistItem(String blockId, String itemId);

// Nouveau : configure la récurrence d'un item
Future<void> setChecklistRecurrence(
  String blockId,
  String itemId,
  RecurrenceType? type,
  {int? intervalValue, List<int>? weekDays}
);

// Modifié : étend resetDailyTasks pour couvrir tous les types de récurrence
Future<void> resetRecurringTasks();
```

### RecurrencePickerSheet (Widget)

**Purpose**: Bottom sheet de configuration de la récurrence, appelé depuis `_showItemOptions`.

```dart
class RecurrencePickerSheet extends StatefulWidget {
  final ChecklistItem item;
  final Color accentColor;
  final void Function(RecurrenceType? type, int? intervalValue, List<int>? weekDays) onSave;
}
```

**Responsabilités** :
- Afficher 4 `ChoiceChip` : Aucune / Quotidien / Tous les X jours / Hebdomadaire / Mensuel
- Pour `interval` : afficher un sélecteur numérique (1–30)
- Pour `weekly` : afficher 7 boutons de jours (Lun–Dim) multi-sélection
- Appeler `onSave` avec les valeurs choisies

---

## Data Models

### ChecklistItem — Champs de récurrence

| Champ | Type Hive | Description |
|---|---|---|
| `recurrenceType` | `RecurrenceType?` (HiveField 4) | Type de récurrence |
| `intervalValue` | `int?` (HiveField 5) | Nb de jours pour le type `interval` |
| `weekDays` | `List<int>?` (HiveField 6) | Jours actifs (1=Lun, 7=Dim) pour `weekly` |
| `nextOccurrence` | `DateTime?` (HiveField 7) | Prochaine date de réapparition |

**Règles de validation** :
- `recurrenceType == interval` → `intervalValue` doit être entre 1 et 365
- `recurrenceType == weekly` → `weekDays` doit contenir au moins 1 élément, valeurs dans [1..7]
- `nextOccurrence` est toujours dans le futur au moment de sa création
- `isDaily` reste fonctionnel pour compatibilité ascendante (équivalent à `recurrenceType == daily`)

---

## Algorithmic Pseudocode

### computeNextOccurrence

```pascal
ALGORITHM computeNextOccurrence(item, from)
INPUT: item: ChecklistItem, from: DateTime
OUTPUT: next: DateTime

BEGIN
  base ← startOfDay(from + 1 day)  // Toujours au moins demain

  MATCH item.recurrenceType WITH
    CASE daily:
      RETURN base

    CASE interval:
      ASSERT item.intervalValue >= 1
      RETURN startOfDay(from + item.intervalValue days)

    CASE weekly:
      ASSERT item.weekDays.length >= 1
      candidate ← base
      FOR i FROM 0 TO 6 DO
        dayOfWeek ← candidate.weekday  // 1=Lun, 7=Dim
        IF dayOfWeek IN item.weekDays THEN
          RETURN candidate
        END IF
        candidate ← candidate + 1 day
      END FOR
      // Fallback (ne devrait pas arriver si weekDays valide)
      RETURN base

    CASE monthly:
      next ← DateTime(from.year, from.month + 1, from.day)
      IF next.month > 12 THEN
        next ← DateTime(from.year + 1, 1, from.day)
      END IF
      RETURN startOfDay(next)
  END MATCH
END
```

**Préconditions** :
- `item.recurrenceType` est non-null
- `from` est une date valide

**Postconditions** :
- `next > from` (toujours dans le futur)
- `next` est normalisé à minuit (startOfDay)

**Invariant de boucle (weekly)** :
- À chaque itération, `candidate` avance d'un jour
- La boucle se termine en au plus 7 itérations

---

### toggleChecklistItem (logique récurrence)

```pascal
ALGORITHM toggleChecklistItem(blockId, itemId)
INPUT: blockId: String, itemId: String
OUTPUT: void (side effect: Hive update)

BEGIN
  block ← hive.get(blockId)
  ASSERT block != null

  updatedList ← block.checklist.map(item =>
    IF item.id == itemId THEN
      newChecked ← NOT item.isChecked

      IF newChecked AND item.recurrenceType != null THEN
        next ← computeNextOccurrence(item, now())
        RETURN item.copyWith(isChecked: true, nextOccurrence: next)
      ELSE IF NOT newChecked THEN
        RETURN item.copyWith(isChecked: false, nextOccurrence: null)
      ELSE
        RETURN item.copyWith(isChecked: true)
      END IF
    ELSE
      RETURN item
    END IF
  )

  hive.put(blockId, block.copyWith(checklist: updatedList))
  notifyListeners()
END
```

---

### resetRecurringTasks

```pascal
ALGORITHM resetRecurringTasks()
INPUT: none
OUTPUT: void (side effect: Hive updates)

BEGIN
  now ← DateTime.now()

  FOR EACH block IN hive.values DO
    IF block.checklist == null THEN CONTINUE END IF

    changed ← false
    updatedList ← block.checklist.map(item =>
      IF item.isChecked AND item.nextOccurrence != null
         AND now >= item.nextOccurrence THEN
        changed ← true
        RETURN item.copyWith(isChecked: false, nextOccurrence: null)
      ELSE IF item.isDaily AND item.isChecked
              AND item.recurrenceType == null
              AND lastResetWasYesterday() THEN
        // Compatibilité ascendante isDaily
        changed ← true
        RETURN item.copyWith(isChecked: false)
      ELSE
        RETURN item
      END IF
    )

    IF changed THEN
      hive.put(block.id, block.copyWith(checklist: updatedList))
    END IF
  END FOR
END
```

**Préconditions** :
- Appelé au démarrage de l'app (dans `BlockService` init)

**Postconditions** :
- Tous les items dont `nextOccurrence <= now` sont réinitialisés (`isChecked=false`, `nextOccurrence=null`)
- Les items `isDaily` sans `recurrenceType` sont gérés par la logique existante

---

## Key Functions with Formal Specifications

### RecurrenceService.formatLabel

```dart
static String formatLabel(ChecklistItem item)
```

**Préconditions** :
- `item.recurrenceType != null`

**Postconditions** :
- Retourne une chaîne non-vide
- `daily` → `"Quotidien"`
- `interval` → `"J+{intervalValue}"` (ex: `"J+3"`)
- `weekly` → jours abrégés séparés par virgule (ex: `"Lun, Jeu"`)
- `monthly` → `"Mensuel"`

### ChecklistModuleWidget — filtre de visibilité

```dart
List<ChecklistItem> get _visibleItems
```

**Préconditions** :
- `widget.items` est la liste complète depuis Hive

**Postconditions** :
- Un item récurrent coché (`isChecked=true && nextOccurrence != null && now < nextOccurrence`) est exclu
- Tous les autres items sont inclus (cochés normaux restent visibles dans la section "Done")

---

## Example Usage

```dart
// 1. Configurer une récurrence hebdomadaire (Lundi + Jeudi)
await blockService.setChecklistRecurrence(
  blockId,
  itemId,
  RecurrenceType.weekly,
  weekDays: [1, 4], // 1=Lun, 4=Jeu
);

// 2. Cocher la tâche → calcule nextOccurrence automatiquement
await blockService.toggleChecklistItem(blockId, itemId);
// item.nextOccurrence = prochain Lundi ou Jeudi après aujourd'hui

// 3. Au démarrage de l'app
await blockService.resetRecurringTasks();
// Les items dont nextOccurrence <= now sont réinitialisés

// 4. Affichage du label
final label = RecurrenceService.formatLabel(item); // "Lun, Jeu"
```

---

## Error Handling

### Scénario 1 : weekDays vide pour weekly

**Condition** : L'utilisateur sélectionne "Hebdomadaire" sans choisir de jour  
**Réponse** : Le bouton "Enregistrer" du `RecurrencePickerSheet` est désactivé tant qu'aucun jour n'est sélectionné  
**Récupération** : Aucune persistance, l'utilisateur doit sélectionner au moins un jour

### Scénario 2 : nextOccurrence dans le passé (données corrompues)

**Condition** : Un item a `nextOccurrence` dans le passé mais `isChecked=true`  
**Réponse** : `resetRecurringTasks()` le détecte et le réinitialise au prochain appel  
**Récupération** : L'item redevient visible et non-coché

### Scénario 3 : Migration depuis isDaily

**Condition** : Items existants avec `isDaily=true` et `recurrenceType=null`  
**Réponse** : `resetDailyTasks()` continue de fonctionner pour ces items (compatibilité ascendante)  
**Récupération** : Aucune migration forcée nécessaire

### Scénario 4 : intervalValue invalide (0 ou négatif)

**Condition** : Valeur corrompue en base  
**Réponse** : `computeNextOccurrence` utilise `max(1, intervalValue)` comme garde-fou  
**Récupération** : Retourne `startOfDay(from + 1 day)` au minimum

---

## Testing Strategy

### Unit Testing

- `RecurrenceService.computeNextOccurrence` : tester les 4 types, cas limites (fin de mois, fin d'année, weekDays avec un seul jour)
- `RecurrenceService.formatLabel` : vérifier le format pour chaque type
- `BlockService.toggleChecklistItem` : vérifier que `nextOccurrence` est calculé uniquement pour les items récurrents
- `BlockService.resetRecurringTasks` : vérifier la réinitialisation correcte, la compatibilité `isDaily`

### Property-Based Testing

**Bibliothèque** : `dart_test` avec générateurs manuels (pas de lib PBT native Dart courante)

Propriétés à vérifier :
- `∀ item récurrent, ∀ from : computeNextOccurrence(item, from) > from`
- `∀ item weekly avec weekDays non-vide : le jour retourné ∈ weekDays`
- `∀ item interval avec intervalValue=n : next = startOfDay(from + n jours)`

### Integration Testing

- Cocher un item récurrent → vérifier qu'il disparaît de la vue
- Simuler `now >= nextOccurrence` → vérifier que `resetRecurringTasks` le réaffiche
- Ouvrir `RecurrencePickerSheet`, configurer, sauvegarder → vérifier la persistance Hive

---

## Performance Considerations

- `resetRecurringTasks()` itère tous les blocks au démarrage : acceptable car appelé une seule fois et Hive est en mémoire
- Le filtre de visibilité dans le widget est O(n) sur la liste des items : négligeable pour des listes de checklist typiques (< 100 items)
- Pas de timer en arrière-plan : la réinitialisation se fait uniquement au démarrage de l'app (même pattern que `resetDailyTasks`)

---

## Security Considerations

- Aucune donnée sensible dans les champs de récurrence
- `nextOccurrence` est une `DateTime` locale, pas de synchronisation réseau
- Les champs Hive sont typés, pas d'injection possible

---

## Dependencies

- `hive` / `hive_flutter` : déjà présent — persistance des nouveaux champs
- `hive_generator` + `build_runner` : déjà présent — regénération de `block_model.g.dart`
- `flutter/material.dart` : `ChoiceChip`, `BottomSheet` pour le picker
- `lucide_icons` : déjà présent — icône `LucideIcons.repeat` pour l'affichage
- Aucune nouvelle dépendance externe requise

---

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system — essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

### Property 1: nextOccurrence est toujours dans le futur

*For any* `ChecklistItem` with a non-null `recurrenceType` and *any* valid `from` date, `RecurrenceService.computeNextOccurrence(item, from)` SHALL return a `DateTime` strictly greater than `from`.

**Validates: Requirements 2.5**

---

### Property 2: nextOccurrence est normalisé à minuit

*For any* `ChecklistItem` with a non-null `recurrenceType` and *any* valid `from` date, the result of `RecurrenceService.computeNextOccurrence(item, from)` SHALL have a time component of 00:00:00 (startOfDay).

**Validates: Requirements 2.6**

---

### Property 3: Calcul exact pour le type interval

*For any* `ChecklistItem` with `recurrenceType == interval` and `intervalValue == n` (1 ≤ n ≤ 365), and *any* valid `from` date, `RecurrenceService.computeNextOccurrence(item, from)` SHALL return exactly `startOfDay(from + n days)`.

**Validates: Requirements 2.2**

---

### Property 4: Le jour retourné pour weekly appartient à weekDays

*For any* `ChecklistItem` with `recurrenceType == weekly` and a non-empty `weekDays` list, and *any* valid `from` date, the weekday of `RecurrenceService.computeNextOccurrence(item, from)` SHALL be an element of `weekDays`.

**Validates: Requirements 2.3**

---

### Property 5: formatLabel retourne toujours une chaîne non-vide

*For any* `ChecklistItem` with a non-null `recurrenceType`, `RecurrenceService.formatLabel(item)` SHALL return a non-empty string.

**Validates: Requirements 3.5**

---

### Property 6: formatLabel pour interval suit le format "J+n"

*For any* `ChecklistItem` with `recurrenceType == interval` and *any* `intervalValue` n, `RecurrenceService.formatLabel(item)` SHALL return the string `"J+{n}"`.

**Validates: Requirements 3.2**

---

### Property 7: Cochage d'un item récurrent calcule nextOccurrence

*For any* `ChecklistItem` with a non-null `recurrenceType` and `isChecked == false`, after calling `BlockService.toggleChecklistItem`, the item SHALL have `isChecked == true` and `nextOccurrence` set to a value strictly greater than the time of the call.

**Validates: Requirements 4.1**

---

### Property 8: Décochage efface toujours nextOccurrence

*For any* `ChecklistItem` with `isChecked == true` (with or without `recurrenceType`), after calling `BlockService.toggleChecklistItem`, the item SHALL have `isChecked == false` and `nextOccurrence == null`.

**Validates: Requirements 4.2**

---

### Property 9: Filtre de visibilité — items récurrents cochés masqués jusqu'à nextOccurrence

*For any* list of `ChecklistItem`, the visible list computed by `ChecklistModuleWidget` SHALL exclude all items where `isChecked == true` AND `nextOccurrence != null` AND `now < nextOccurrence`, and SHALL include all other items.

**Validates: Requirements 5.1, 5.2, 5.3**

---

### Property 10: resetRecurringTasks réinitialise les items échus

*For any* set of `ChecklistItem` where some have `isChecked == true` AND `nextOccurrence <= now`, after calling `BlockService.resetRecurringTasks()`, all such items SHALL have `isChecked == false` and `nextOccurrence == null`.

**Validates: Requirements 6.2**

---

### Property 11: resetRecurringTasks ne modifie pas les items non-échus

*For any* set of `ChecklistItem` where all items have `nextOccurrence > now` (or `nextOccurrence == null` with `isChecked == false`), after calling `BlockService.resetRecurringTasks()`, all items SHALL remain unchanged.

**Validates: Requirements 6.4**

---

### Property 12: Suppression de la récurrence efface tous les champs associés

*For any* `ChecklistItem` with a non-null `recurrenceType`, after calling `BlockService.setChecklistRecurrence` with `recurrenceType == null`, the item SHALL have `recurrenceType == null`, `intervalValue == null`, `weekDays == null`, and `nextOccurrence == null`.

**Validates: Requirements 7.7**
