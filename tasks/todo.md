# Tasks: baseline

Plan: [plan.md](plan.md) · Spec: [SPEC-baseline.md](../spec/SPEC-baseline.md)

Every task ends with a passing `scripts/check.sh` (from Task 3 on) and its own commit.

## Phase 1: One codebase with a safety check

- [x] **Task 1: Land the unmerged work** (R1)
  - Acceptance: the branch contains both meeting commits with their history, plus Fix a Word as its own commit; the main folder and other worktrees are untouched
  - Verify: all 104 unit tests pass; the app builds; the Fix a Word code matches the main folder's
  - Depends on: none
  - Files: merge of `claude/whisperflow-meeting-features-b9f44c`, plus the 5 Fix a Word files. Commit `spec/` and `tasks/` first
- [x] **Task 2: Apply the formatter** (R2)
  - Acceptance: `.swift-format` holds the agreed settings; the commit contains only formatting
  - Verify: strict formatting check is clean; 104 tests pass; the app builds
  - Depends on: 1
  - Files: `.swift-format`, then about 26 Swift files changed by the tool
- [x] **Task 3: Add `scripts/check.sh`** (R2)
  - Acceptance: formatting, tests and build run at the same time and failures name the step; `--models` adds the real-model tests; under 60 s warm
  - Verify: passes clean; fails for a deliberately broken test, build and format, each undone afterwards; record the time
  - Depends on: 2
  - Files: `scripts/check.sh`, `.gitignore`
- [x] **Task 4: Make `install.sh` safe** (R2)
  - Acceptance: a failing check stops before the installed app is touched; the previous app is kept in `build/previous/`
  - Verify: run against a temporary install folder with a failing and a passing check; the real app is not replaced
  - Depends on: 3
  - Files: `scripts/install.sh`
- [x] **Task 5: Write `CLAUDE.md` and update the README** (R1, R3)
  - Acceptance: `CLAUDE.md` is under 80 lines; the README covers Meeting Mode, microphone choice, computer audio and Fix a Word
  - Verify: every command in both files runs; every feature described exists in the menu code
  - Depends on: 4
  - Files: `CLAUDE.md`, `README.md`

### Checkpoint A
- [x] The check passes, and the app matches what the user runs today plus Fix a Word

## Phase 2: Self-contained bug fixes

- [x] **Task 6: Find out how remaps behave per device** (R8)
  - Acceptance: we know whether a global write replaces per-device remaps, and how to restore them; the findings are added to `plan.md`
  - Verify: remaps before and after the experiment are identical
  - Depends on: 3
  - Files: `tasks/plan.md`
- [x] **Task 7: Leave other key remaps alone** (R8, R9)
  - Acceptance: turning ours on or off changes only the 🎤 entry; an earlier 🎤 mapping comes back; F5 is never remapped
  - Verify: failing tests first; then a real extra remap survives turning ours on and off
  - Depends on: 6
  - Files: `KeyRemapping.swift` and tests (core), `DictationKeyRemapper.swift`
- [x] **Task 8: Restore the original clipboard after quick pastes** (R7)
  - Acceptance: two pastes 0.1 s apart restore the original; a copy made in between is kept
  - Verify: failing tests first; then a check with rich text and an image on the clipboard
  - Depends on: 3
  - Files: `ClipboardLoan.swift` and tests (core), `TextInserter.swift`

### Checkpoint B
- [x] The check passes, and both fixes work on the Mac

## Phase 3: Split `AppController`, same behavior

- [x] **Task 9: Move settings into `AppSettings`** (R4)
  - Acceptance: every setting loads and saves under its current key; changing the key or model still takes effect at once
  - Verify: tests load a settings store written in today's format; the menu toggles work
  - Depends on: 8
  - Files: `SettingsStore.swift` and tests (core: keys, defaults, reading and writing), `AppSettings.swift`, `AppController.swift`, `DictionMacApp.swift`
- [x] **Task 10: Move permissions and vocabulary out** (R4)
  - Acceptance: `PermissionsMonitor` and `VocabularyController` own their state; Fix a Word, Fix a Name and contact names work as before
  - Verify: the check passes; menu status and the vocabulary summary update live
  - Depends on: 9
  - Files: `PermissionsMonitor.swift`, `VocabularyController.swift`, `AppController.swift`, `DictionMacApp.swift`
- [x] **Task 11: Move meetings into `MeetingController`** (R4)
  - Acceptance: start, stop, the clock, warnings and save-on-quit work as before; dictation still pauses during a meeting
  - Verify: the check passes; a short real meeting saves a transcript
  - Depends on: 10
  - Files: `MeetingController.swift`, `AppController.swift`, `DictionMacApp.swift`
- [x] **Task 12: Describe today's dictation rules in `DictationFlow`** (R4)
  - Acceptance: hold, tap, double-tap, Esc, shortcut interruption, too-short clips, errors and meetings are all covered, matching today's behavior
  - Verify: unit tests for each rule
  - Depends on: 11
  - Files: `DictationFlow.swift` and tests (core)
- [x] **Task 13: Run dictation through `DictationFlow`** (R4)
  - Acceptance: `DictationController` carries out the effects; `AppController` has no recording, transcription, meeting, permission or settings-storage logic
  - Verify: the check with `--models` passes; the app launches; the menu and pill show each state
  - Depends on: 12
  - Files: `DictationController.swift`, `AppController.swift`, `OverlayController.swift`, `DictionMacApp.swift`

### Checkpoint C
- [x] The app behaves as it did at Checkpoint B, and success criterion 9 is met

## Phase 4: Never drop a dictation

- [x] **Task 14: Dictate while transcribing** (R5)
  - Acceptance: a press during transcription records at once; pastes keep spoken order, each exactly once; Esc cancels only the current recording
  - Verify: failing tests first; then paste while holding each of the four key choices
  - Depends on: 13
  - Files: `DictationFlow.swift` and tests, `DictationController.swift`, `OverlayController.swift`
- [x] **Task 15: Retry a failed transcription** (R6)
  - Acceptance: the menu shows **Retry Last Dictation** after a failure; it reuses the same audio; the audio is dropped as the spec says and never written to disk
  - Verify: failing tests first; then force a failure in a debug build and retry it
  - Depends on: 14
  - Files: `DictationFlow.swift` and tests, `DictationController.swift`, `DictionMacApp.swift`

## Phase 5: Finish

- [ ] **Task 16: Final check** (all)
  - Acceptance: all ten success criteria are met, with results recorded in the spec; the README is current
  - Verify: `scripts/check.sh --models`; a code review of the whole branch; **ask to install**; the user runs the manual checks; **ask to push and merge**
  - Depends on: 5, 7, 15
  - Files: `spec/SPEC-baseline.md`, `README.md`

### Manual checks (user, after installing)
- [x] The 🎤 button dictates while held
- [ ] fn + 🎤 (F5) still acts as F5
- [ ] Double-tap for hands-free, and Esc to cancel
- [ ] Two quick dictations in a row land in order
- [ ] Copied text is still on the clipboard after dictating
- [x] A short meeting saves a transcript
- [x] Connecting AirPods (or another headset) during a meeting keeps both sides in the transcript
- [ ] Other key remaps survive quitting DictionApp
