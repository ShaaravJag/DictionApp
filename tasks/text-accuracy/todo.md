# Tasks: Text Accuracy

Plan: [plan.md](plan.md) · Spec: [SPEC-text-accuracy.md](../../spec/SPEC-text-accuracy.md)

Every task ends with a passing `scripts/check.sh` and its own commit. No existing test is edited, except the expected lines in Task 1's phrase list.

- [x] **Task 1: Test what the measured phrases do today** (success criterion 3)
  - Acceptance: every distinct model output from the 174 phrases is listed with what we paste now; known mistakes are marked
  - Verify: the test passes on today's rules; changing a rule on purpose makes it fail
  - Depends on: none
  - Files: `ModelPhrasesTests.swift`
- [x] **Task 2: Record the sentences** (A5)
  - Acceptance: `scripts/voice-test.sh record` shows one sentence at a time, and lets you redo one, stop, and carry on later; `delete` removes everything; nothing is written inside the project
  - Verify: a silent dry run with a synthetic voice in a temporary folder; the user records one sentence to prove the microphone works
  - Depends on: none
  - Files: `Package.swift`, `Sources/VoiceTest/` (tool and sentences), `scripts/voice-test.sh`
- [x] **Task 3: Score the recordings** (A5)
  - Acceptance: `scripts/voice-test.sh` prints a score for each group and every sentence that came out wrong; it can rescore without running the model again
  - Verify: tests for the scoring; a full run with synthetic recordings
  - Depends on: 2
  - Files: `Sources/VoiceTest/`, its tests, `CLAUDE.md`, `README.md`

### Checkpoint A
- [ ] Set aside: the user has recorded the sentences and seen the first scores

- [x] **Task 4: Clock times** (A1)
  - Acceptance: every A1 example passes in Standard and Casual, and every decimal, price and version stays the same
  - Verify: failing tests first; only the time lines change in the phrase list
  - Depends on: 1
  - Files: `SpokenNumbers.swift` and its tests, `ModelPhrasesTests.swift`
- [x] **Task 5: Filler words** (A2)
  - Acceptance: "ER", "10 mm" and "say ah" are kept; "Hm" is removed; "Mm-hmm" isn't cut in half; no stray comma after "was"
  - Verify: failing tests first; only filler lines change in the phrase list
  - Depends on: 4
  - Files: `TextFormatter.swift` and its tests, `ModelPhrasesTests.swift`
- [x] **Task 6: Command words used as ordinary words** (A3)
  - Acceptance: every A3 example is unchanged, and every listed command still works
  - Verify: failing tests first; only command-word lines change in the phrase list
  - Depends on: 5
  - Files: `SpokenPunctuation.swift` and its tests, `ModelPhrasesTests.swift`
- [x] **Task 7: Small numbers** (A4)
  - Acceptance: fractions and "zero chance" stay words; "1 in 5" matches; other numbers still become digits
  - Verify: failing tests first; only those lines change in the phrase list
  - Depends on: 6
  - Files: `SpokenNumbers.swift` and its tests, `ModelPhrasesTests.swift`

### Checkpoint B
- [x] All A1 to A4 examples pass, and no mistakes are left marked in the phrase list

- [x] **Task 8: Final check** (all, except scoring the user's voice)
  - Acceptance: the six success criteria are met and recorded, with scores only; mistakes the voice test found are listed for the user; the README is current
  - Verify: `scripts/check.sh --models`; time a 200-word dictation; score the user's voice with the old and new rules; code review; scan the commits for private content; **ask to install**; **ask to push and merge**
  - Depends on: 3, 7, and the user's recordings
  - Installed 2026-12-23 (`cc7b331`). The user tried it, said it works, and chose to finish here. The voice test is ready whenever they want it: `scripts/voice-test.sh record`
  - Files: `spec/SPEC-text-accuracy.md`, `README.md`
