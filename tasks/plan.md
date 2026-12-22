# Implementation Plan: baseline

Source spec: [spec/SPEC-baseline.md](../spec/SPEC-baseline.md)
Tasks: [todo.md](todo.md)

## Overview

Land the unmerged work, put a safety check around it, fix the two self-contained bugs (key remaps, clipboard), split `AppController` without changing behavior, then fix the two bugs that need the new structure (dictating while transcribing, retry).

```
1 land work → 2 format → 3 check → 4 install, 5 docs
                            ├── 6 remap experiment → 7 remap fix
                            ├── 8 clipboard fix
                            └── 9 settings → 10 permissions, vocabulary → 11 meetings
                                    → 12 flow rules → 13 flow in app → 14 overlap → 15 retry
                                                                               → 16 final check
```

Tasks run one at a time. 9–15 all edit `AppController`, and running the rest in parallel would save little.

## Architecture Decisions

1. **Dictation rules become a state machine in `DictationCore`.** `DictationFlow` takes events (press, release, Esc, transcribed, failed, retry) and returns effects (start recording, transcribe job 3, paste job 3). It has no timers, audio or AppKit, so every rule can be unit tested. The app only carries out the effects.
2. **Recording and transcribing become separate states.** Today one `phase` holds both, which is why a press during transcription is ignored. Recording will be on or off, next to an ordered queue of jobs. The pill shows recording first.
3. **Jobs run one after another.** The model handles one clip at a time anyway, and a single queue guarantees paste order. Each job keeps the settings, style and model it was recorded with. Text around the cursor is still read just before pasting.
4. **The clipboard is borrowed once.** The first paste saves the clipboard, later pastes extend the loan, and it is restored after the last one. Any change we didn't make ends the loan without restoring. This logic goes in `DictationCore`; `TextInserter` keeps the AppKit calls.
5. **Remaps are merged, not replaced.** A pure function adds or removes only the 🎤 entry. `hidutil` accepts `--matching`, so remaps can be written per device if the experiment shows that's needed.
6. **Extracted parts are their own observable objects.** `AppSettings`, `PermissionsMonitor`, `VocabularyController`, `MeetingController` and `DictationController` are passed to the menu separately. `AppController` creates and connects them. Saved-settings keys don't change.
7. **Formatter settings follow the existing style.** Four spaces, 120 columns, with four rules turned off that fight the current code. A trial run changed 26 files, after which strict checking passed and the app and all 104 tests still passed.

### Remap findings (Task 6, 2026-12-22)

- macOS keeps one list for all devices, which devices connected later inherit, plus a list per connected device.
- Writing the list for all devices replaces every per-device list. The old code did this on every launch and quit.
- The public `IOHIDEventSystemClient` API reads and writes both, so the app no longer needs to run `hidutil`.
- The fix writes the shared list, then restores any device that had its own. The state after the experiment was identical to before.

## Risks and Mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Per-device remaps get spread to other devices or lost | High | Task 6 tests this before any code is written. If remaps can't be restored safely, stop and ask |
| Pasting while the dictation key is held (Fn, right ⌥, right ⌘) changes ⌘V into another shortcut | High | This is new with overlapping dictation. Task 14 tests every key choice; if one misbehaves, hold the paste until release |
| The split changes behavior unnoticed | Medium | Write tests for today's behavior first, move one part per commit, run the check each time |
| The menu stops updating after the split | Medium | Check the menu's live items (status, meeting clock, contact count) after tasks 9–11 |
| Landing on `main` collides with the uncommitted Fix a Word changes in the main folder | Medium | Leave that folder alone. Compare it with the landed version and ask before clearing it |
| Real-model tests don't show accuracy for the user's voice | Low here | Out of scope for this module; `text-accuracy` covers it |

## Needs the User

- **Approving this plan covers** Task 6 briefly adding one harmless test remap (F19 → F20) and removing it.
- **Ask separately before** installing the new build and before pushing or merging to `main`.
- **Manual checks in Task 16** need the user's voice and keyboard.

## Open Questions

None. Task 6 may raise one.
