# Implementation Plan: Secure Dictaphone

## Overview

Complete the inline audio recording feature in `BlockPage`. The two main files (`AudioRecordingService`, `AudioRecorderToolbar`) already have a partial implementation — tasks focus on the missing pieces: `accentColor` support, `FolderLockedException` handling, `AnimatedSwitcher` integration, and property-based tests for the 9 correctness properties.

## Tasks

- [x] 1. Add RECORD_AUDIO permission to AndroidManifest.xml
  - Add `<uses-permission android:name="android.permission.RECORD_AUDIO" />` to `android/app/src/main/AndroidManifest.xml` if not already present
  - _Requirements: 3.1_

- [-] 2. Complete `AudioRecordingService`
  - [x] 2.1 Harden `startRecording()` with explicit permission check and descriptive exception
    - Ensure `startRecording()` throws `Exception('Microphone permission not granted')` when `checkPermission()` returns false
    - Verify `_tempPath` is set before `_audioRecorder.start()` so `cancelRecording()` can clean up even if `stop()` returns null
    - _Requirements: 3.1, 3.2, 3.3_

  - [ ]* 2.2 Write property test for Permission 2 — permission denied always throws
    - **Property 2: Permission denied always throws**
    - Mock `Permission.microphone.request()` to return `PermissionStatus.denied`
    - Assert `startRecording()` throws and no `.m4a` file is created in temp dir
    - **Validates: Requirements 3.2**

  - [x] 2.3 Harden `cancelRecording()` to use stored `_tempPath` as fallback
    - If `_audioRecorder.stop()` returns null, fall back to deleting `_tempPath` directly
    - _Requirements: 3.8_

  - [ ]* 2.4 Write property test for Property 4 — cancel always deletes the temp file
    - **Property 4: Cancel always deletes the temp file**
    - Start a real (or mocked) recording session, call `cancelRecording()`, assert the temp `.m4a` path no longer exists on disk
    - **Validates: Requirements 3.8**

  - [ ]* 2.5 Write property test for Property 3 — pause then resume is a round trip
    - **Property 3: Pause then resume is a round trip**
    - Start recording, call `pause()` then `resume()`, assert `_tempPath` still exists and recorder is active
    - **Validates: Requirements 3.6**

- [x] 3. Complete `AudioRecorderToolbar` widget
  - [x] 3.1 Add `accentColor` parameter and wire it to waveform bars
    - Add `final Color? accentColor;` field to `AudioRecorderToolbar`
    - Update `const AudioRecorderToolbar({..., this.accentColor})` constructor
    - Replace hardcoded `Colors.purpleAccent` in waveform bars with `widget.accentColor ?? Colors.purpleAccent`
    - _Requirements: 2.4_

  - [x] 3.2 Wrap toolbar in `AnimatedSwitcher` in `_buildQuickInput`
    - In `lib/pages/block_page.dart`, wrap the `if (_isRecordingMode) AudioRecorderToolbar(...) else if (_showMediaToolbar) _buildMediaToolbar(...)` block with an `AnimatedSwitcher` (duration 200ms, `FadeTransition`)
    - Pass `accentColor: safeBlock.accentColor != null ? Color(safeBlock.accentColor!) : null` to `AudioRecorderToolbar`
    - _Requirements: 2.1, 2.4_

- [x] 4. Implement `onFinished` callback with full error handling in `BlockPage`
  - [x] 4.1 Replace the current bare `createSample` call with the full error-handling flow
    - In `_buildQuickInput`, replace the existing `onFinished` body with the design-specified flow:
      - `setState(() => _isRecordingMode = false)` first
      - `await context.read<BlockService>().createSample(...)` — note: `createSample` already handles file deletion internally, remove the manual `rawFile.deleteSync()` call
      - Catch `FolderLockedException` → show SnackBar asking user to unlock
      - Catch generic `Exception` → show descriptive SnackBar
      - Call `_loadData()` only on success
    - _Requirements: 4.1, 4.2, 4.3, 4.4, 4.5, 5.1, 5.3, 6.2, 6.4_

  - [ ]* 4.2 Write property test for Property 8 — recording mode resets after any terminal action
    - **Property 8: Recording mode resets to false after any terminal action**
    - Use widget test with mocked `BlockService`; trigger stop+save success, stop+save failure, and cancel; assert `_isRecordingMode == false` in all cases
    - **Validates: Requirements 5.3**

- [ ] 5. Checkpoint — Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

- [ ] 6. Write property-based tests for `BlockService.createSample` encryption logic
  - [ ] 6.1 Write property test for Property 5 — sealed folder always encrypts
    - **Property 5: Sealed folder always encrypts before persisting**
    - Mock `EncryptionService.encryptFileWithKey` to return a `.enc` path; assert the Hive entry's `filePaths[0]` ends with `.enc` and the original temp file is deleted
    - **Validates: Requirements 4.2, 4.5**

  - [ ] 6.2 Write property test for Property 6 — non-sealed folder never encrypts
    - **Property 6: Non-sealed folder never encrypts**
    - Call `createSample` with a block that has no `folderId`; assert the stored path ends with `.m4a` (no `.enc` suffix)
    - **Validates: Requirements 4.3**

  - [ ] 6.3 Write property test for Property 7 — encryption failure is atomic
    - **Property 7: Encryption failure is atomic — no ghost entry**
    - Mock `EncryptionService.encryptFileWithKey` to throw; call `createSample`; assert the exception propagates and no new `Block` entry exists in the Hive box
    - **Validates: Requirements 4.4, 6.2**

  - [ ] 6.4 Write property test for Property 9 — locked folder throws FolderLockedException
    - **Property 9: Locked folder throws FolderLockedException**
    - Call `createSample` targeting a sealed folder whose key is absent from `_unlockedFolderKeys`; assert `FolderLockedException` is thrown and Hive box is unchanged
    - **Validates: Requirements 6.4**

- [ ] 7. Write property-based tests for pure UI logic
  - [ ] 7.1 Write property test for Property 1 — timer format is always MM:SS
    - **Property 1: Timer format is always MM:SS**
    - Run 200+ iterations with random non-negative integers (0 to 7199); assert `_formatTime(n)` matches `^\d{2}:\d{2}$` and minutes/seconds are arithmetically correct
    - **Validates: Requirements 2.2**

- [ ] 8. Final checkpoint — Ensure all tests pass
  - Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for faster MVP
- `record` and `permission_handler` are already present in `pubspec.yaml` — no dependency changes needed
- `EncryptionService` already uses `compute()` — no changes needed there
- `BlockService.createSample()` already handles encryption and file deletion — task 4.1 removes the redundant manual deletion in `block_page.dart`
- Property tests should use `fast_check` (pub.dev) or manual generators with `dart_test`; minimum 100 iterations per property
- Each property test file should be annotated: `// Feature: secure-dictaphone, Property N: <title>`
