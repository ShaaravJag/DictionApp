# Capability Map: DictionApp V1

Status: approved 2026-12-22

DictionApp is a private, on-device dictation app for one user on one Mac.

| Module id | Responsibility | Depends on |
|---|---|---|
| baseline | Land the unmerged work, add a one-command check and project instructions, break up `AppController`, fix four lost-work bugs | none |
| text-accuracy | Fix text-rule mistakes; measure words and names against recordings of the user's own voice | baseline |
| vocabulary-editor | A window to add, change and remove names, slang and swaps without touching the file's format | baseline |
| interface | Settings window, dictation history | baseline |

Build order: baseline → vocabulary-editor → text-accuracy → interface

Each module gets its own spec here (`spec/SPEC-<module id>.md`), reviewed before it is planned or built.

## Out of Scope (Deferred)

- **On-device AI cleanup** (self-corrections, run-ons, lists): not a priority for V1. If built, it must run on the Mac.
- **iPhone app:** `DictationCore` stays platform-neutral so this remains possible.
- **Anything for other users** (notarization, auto-update, onboarding): the app is for one person.
