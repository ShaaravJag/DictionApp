# Spec: baseline — V1

Status: approved 2026-12-22
Module: `baseline` in [capability-map.md](capability-map.md)

## Objective

Put everything DictionApp already does on one branch, make it safe to change, and fix four bugs that lose the user's work. Apart from those fixes, the app behaves as it does today.

The user is one person on one Mac who dictates into many apps. This module succeeds when `main` matches the app they run, one command says whether a change is safe, and dictation no longer drops words, the clipboard or key remaps.

## Current Behavior

- Meeting Mode, the microphone picker and computer audio exist only on the local branch `claude/whisperflow-meeting-features-b9f44c`. "Fix a Word" exists only as uncommitted changes in the main folder.
- A trial combination of the two applied without conflicts, built, and passed all 104 unit tests (2026-12-22).
- `AppController` handles settings, permissions, vocabulary, meetings, recording, transcription and pasting. The app target has no tests.
- There is no automated check, formatter configuration or `CLAUDE.md`. `install.sh` deletes the installed app without running tests.

## Requirements

### R1. One codebase
- `main` contains Meeting Mode, the microphone picker, computer audio and Fix a Word, keeping the original commits of the meeting branch.
- The README describes all of them. Today it mentions none.

### R2. One-command check
- `scripts/check.sh` checks formatting, runs the unit tests and builds the app. It exits non-zero if any step fails and names that step.
- Independent steps run at the same time. With a warm build it finishes within 60 seconds on the user's Mac.
- `scripts/check.sh --models` also runs the real-model tests.
- `scripts/install.sh` runs the check first and leaves the installed app alone if it fails. It keeps the previous app in `build/previous/` so a bad install can be undone.

### R3. Project instructions
- `CLAUDE.md` gives the commands, layout, conventions and boundaries from this spec in under 80 lines.

### R4. Smaller, testable pieces
- `AppController` only connects the parts and exposes state to the interface.
- Settings, meeting control, permissions and the dictation flow each have their own type.
- Decisions that don't need macOS APIs (what a key press does, paste order, when to restore the clipboard, how remaps merge) live in `DictationCore` and have unit tests.
- Saved settings and the vocabulary file keep working with no migration.

### R5. Dictate while transcribing
- Pressing the key during transcription starts a new recording immediately.
- Finished dictations are pasted in the order they were spoken, each exactly once.
- Esc cancels only the current recording, not one already being transcribed.

### R6. Retry a failed transcription
- If transcription fails, the recording stays in memory and the menu offers **Retry Last Dictation**.
- A retry pastes into the app that is in front when the retry finishes.
- The recording is dropped after a successful retry, when a newer recording fails, or on quit. It is never written to disk.

### R7. Protect the clipboard
- After one or more pastes, the clipboard holds what it held before the first one, even when pastes are less than 0.6 s apart.
- If the user or another app copies something in the meantime, that newer content is kept.

### R8. Protect other key remaps
- Turning the 🎤 remap on or off leaves every other `hidutil` mapping as it was.
- If the 🎤 key was already mapped to something else, that mapping returns when DictionApp quits or switches keys.

### R9. The dictation key is the MacBook's 🎤 button
- The default key is the 🎤 button in the F5 position, identified by its own signal (HID usage `0x0C/0xCF`), not by F5.
- F5 itself (fn + 🎤) is never remapped or intercepted, and keeps working in other apps.
- Fn, right ⌥ and right ⌘ stay available as alternatives in the menu.

## Tech Stack

- Swift 6.4 toolchain in Swift 5 language mode, SwiftUI and AppKit, macOS 15 or later
- FluidAudio 0.18.4 (Parakeet Ultra, plus CTC 110M for vocabulary)
- XcodeGen for the Xcode project; `swift-format` as shipped with Xcode
- No new dependencies

## Commands

```bash
scripts/check.sh                      # formatting, unit tests, app build (new)
scripts/check.sh --models             # the same, plus real-model tests (new)
scripts/install.sh                    # check, build Release, install to /Applications
xcodegen generate                     # after adding or removing app files
swift test --package-path Packages/DictationCore
```

## Project Structure

```
Packages/DictationCore/Sources/   engine and testable decisions; no AppKit
Packages/DictationCore/Tests/     unit tests and opt-in real-model tests
DictionMac/                       macOS app: keys, pasting, permissions, interface
scripts/                          check and install
spec/                             capability map and module specs
tasks/                            plan and task list for the current module
```

## Code Style

Follow the existing code: small value types, plain names, and comments that explain why.

```swift
/// Drops a single period at the very end ("see you at 5." -> "see you at 5").
/// Keeps "?", "!", and ellipses.
static func droppingFinalPeriod(_ text: String) -> String
```

- Four-space indentation, 120-column target, formatted by `swift-format`.
- Doc comments on text rules include an example.
- No force unwraps outside tests, except for compile-time constants.
- The first formatting pass is its own commit, with no other changes in it.

## Testing Strategy

- **Framework:** Swift Testing, in `Packages/DictationCore/Tests`.
- **Unit tests:** every bug fix starts with a test that fails on today's logic. R5–R8 are covered through the logic moved into `DictationCore`.
- **Real-model tests:** run before each install that changes audio or transcription code. They use synthetic voices, so they catch breakage but don't measure accuracy for the user's voice.
- **By hand, in the real app:** hold to talk, double-tap, Esc, two quick dictations, a short meeting, a headset connected mid-meeting, and key remaps before and after quitting.
- No coverage percentage. Each requirement needs a named test or a listed manual check.

## Boundaries

- **Always:** run `scripts/check.sh` before each commit; keep audio, transcripts, contacts and vocabulary on the Mac; keep refactoring and behavior changes in separate commits.
- **Ask first:** installing over `/Applications/DictionApp.app`; pushing or merging to `main`; changing or discarding anything in the main folder or another worktree; adding a dependency; changing saved settings or the vocabulary format.
- **Never:** commit recordings, transcripts, contact names or the user's vocabulary file (the GitHub repository is public); log dictated text; remove or weaken a failing test to make a check pass.

## Success Criteria

1. The branch contains the work in R1, and all 104 existing unit tests still pass.
2. `scripts/check.sh` passes within 60 s warm, and fails when a test, the build or the formatting is deliberately broken.
3. With a failing check, `scripts/install.sh` leaves the installed app unchanged.
4. Tests show that a key press during transcription starts a recording, and that two overlapping dictations paste in spoken order.
5. Tests show that a failed transcription can be retried with the same audio.
6. Tests show that two pastes 0.1 s apart restore the original clipboard, and that a copy made in between survives.
7. Tests show that unrelated remaps survive turning ours on and off. A check with a harmless extra remap confirms it on the Mac.
8. Tests show that the default key is 🎤 and that F5 is never part of our remap.
9. `AppController` contains no recording, transcription, meeting, permission or settings-storage logic.
10. The real-model tests pass, and the manual checks above are recorded with their results.

### Results (2026-12-22)

| # | Result |
|---|---|
| 1 | Met. 164 unit tests pass, including the original 104 (some updated for new behavior) |
| 2 | Met. 3 to 8 s warm; a broken test, build and format were each caught |
| 3 | Met. Tried with a temporary install folder |
| 4–6 | Met by tests, and by running the real controller and model with a private clipboard |
| 7 | Met by tests, and on the Mac with an extra F19 → F20 remap |
| 8 | Met by tests |
| 9 | Met |
| 10 | Real-model tests pass: 0 of 90 everyday sentences damaged, 9 of 22 misheard names fixed. The user confirmed the main manual checks on 2026-12-23; the rest are listed in `tasks/todo.md` |

The user connected AirPods partway through a meeting on 2026-12-23, and it worked.

## Out of Scope (Deferred)

- Text-rule fixes such as "ER" and "five thirty": `text-accuracy`.
- Settings window and dictation history: `interface`. R6 keeps only the last failed recording.
- GitHub Actions: one person works on this, and the local check covers it.
- Swift 6 language mode: worthwhile, but it would mix a large concurrency change into this module.
- Removing a leftover 🎤 remap after a crash: it clears on relaunch and quit, or on restart.

## Open Questions

None that block planning. One risk for the plan: `hidutil` reports remaps per device, so R8 needs a short experiment to confirm how to read and restore them safely.
