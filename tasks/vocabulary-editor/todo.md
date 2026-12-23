# Tasks: Vocabulary Editor

Plan: [plan.md](plan.md) · Spec: [SPEC-vocabulary-editor.md](../../spec/SPEC-vocabulary-editor.md)

Every task ends with a passing `scripts/check.sh` and its own commit.

- [x] **Task 1: Add, change and remove entries safely** (V5, V2)
  - Acceptance: works for names, slang and swaps; the rest of the file is unchanged; an edit that wouldn't read back correctly is refused with a plain reason
  - Verify: failing tests first, including every format-breaking text in the spec
  - Depends on: none
  - Files: `VocabularyEdit.swift` and its tests, `VocabularyFile.swift`, `spec/capability-map.md`
- [x] **Task 2: A window that lists and adds words** (V1, V2)
  - Acceptance: **Words & Names…** is near the top of the menu bar menu, with no keyboard shortcut; clicking it opens the window in front with the cursor in the box; Return adds to the chosen list; edits made in another app show up
  - Verify: ⌘V and dictation work in the window; the app builds; tried with a temporary vocabulary file
  - Depends on: 1
  - Files: `VocabularyWindow.swift`, `VocabularyController.swift`, `VocabularyStore.swift`, `DictionMacApp.swift`

### Checkpoint A
- [x] Adding a name, slang word and swap works from start to finish

- [x] **Task 3: Change, delete and undo** (V3)
  - Acceptance: an entry can be edited or deleted; Undo restores the last change, unless the file has changed since
  - Verify: tests for undo; then by hand in the window
  - Depends on: 2
  - Files: `VocabularyWindow.swift`, `VocabularyFile.swift` and its tests
- [x] **Task 4: Start from the last dictation** (V4)
  - Acceptance: clicking a word fills in what was heard; the two old Fix windows and their menu items are gone
  - Verify: tests for splitting text into words; the app builds
  - Depends on: 2
  - Files: `VocabularyWindow.swift`, `VocabularyController.swift`, `DictionMacApp.swift`
- [x] **Task 5: Warnings** (V6)
  - Acceptance: an everyday word asks before saving; unusable lines from hand edits are listed
  - Verify: tests for finding unusable lines; the warning tried by hand
  - Depends on: 2
  - Files: `Vocabulary.swift` and its tests, `VocabularyWindow.swift`

### Checkpoint B
- [x] All requirements work with a temporary vocabulary file

- [x] **Task 6: Final check** (all)
  - Acceptance: the four success criteria are met and recorded; the README is current
  - Verify: code review; copy the real vocabulary file; **ask to install**; the user adds one real word
  - Depends on: 3, 4, 5
  - Files: `README.md`, `spec/SPEC-vocabulary-editor.md`
