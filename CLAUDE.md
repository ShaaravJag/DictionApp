# DictionApp

Private, on-device dictation for one person on one Mac. Hold the MacBook's 🎤 button, speak, release: the text is pasted at the cursor.

Specs are in `spec/` (start with `capability-map.md`), the current plan and tasks in `tasks/`. Update the spec before changing what it describes.

## Commands

```bash
scripts/check.sh             # formatting, unit tests, app build. Run before every commit
scripts/check.sh --models    # plus the real speech model (minutes). Run after audio or transcription changes
scripts/install.sh           # check, build Release, replace /Applications/DictionApp.app. Ask first
scripts/voice-test.sh        # score the user's own recorded voice (`record` first). Prints their names: don't repeat them
xcodegen generate            # after adding or removing files in DictionMac/
xcrun swift-format format -i -r DictionMac Packages/DictationCore/{Package.swift,Sources,Tests}
```

## Layout

- `Packages/DictationCore/`: audio, transcription, text rules, and every decision that can be tested without macOS UI. No AppKit.
- `Packages/DictationCore/Sources/VoiceTest/`: the voice test, a command-line tool that isn't part of the app. Its recordings stay in Application Support.
- `DictionMac/`: the menu bar app. Keys, pasting, permissions, menu and overlay. No test target, so keep logic out of it.
- `project.yml` is the source of truth for `DictionApp.xcodeproj` and `Info.plist`.

## Text pipeline

Speech model → vocabulary boosting → replacements → `TextFormatter` (fillers, spoken punctuation, numbers) → `WritingStyle` → `ContextualFormatter` (spacing and capitals at the cursor) → paste. The order matters; comments in `TextFormatter` say why.

## Conventions

- Swift 5 language mode, Swift Testing, no new dependencies without asking.
- A bug fix starts with a failing test. Text-rule tests use real phrases: `"three a m" -> "3am"`.
- Keep refactoring, formatting and behavior changes in separate commits.
- Plain names, and comments that explain why.

## Boundaries

- **The GitHub repository is public.** Never commit recordings, transcripts, contact names or the user's `Vocabulary.md`.
- Never log dictated text, and never send audio or text off the Mac.
- The dictation key is the 🎤 button (HID usage 0x0C/0xCF, remapped to F18), not F5. Never remap or intercept F5.
- Ask before installing, pushing, merging to `main`, adding dependencies, or changing saved settings or the vocabulary format.
- Never weaken or remove a failing test to get a pass.
