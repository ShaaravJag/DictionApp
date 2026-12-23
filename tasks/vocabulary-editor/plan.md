# Implementation Plan: Vocabulary Editor

Source spec: [SPEC-vocabulary-editor.md](../../spec/SPEC-vocabulary-editor.md) · Tasks: [todo.md](todo.md)

Finished 2026-12-23. It has its own folder because `tasks/todo.md` still had the baseline's manual checks open.

## Overview

Build safe edits to the file first, then a small window on top: adding, then changing and removing, then starting from a mistake. The app stays usable after every task.

```
1 safe edits → 2 window that adds → 3 change, delete, undo ─┐
                                  → 4 from last dictation ──┼→ 6 final check
                                  → 5 warnings ─────────────┘
```

## Decisions

1. **Keep `Vocabulary.md` as the only copy.** The window is a view of it. Nothing to migrate, and editing by hand still works.
2. **Edit single lines, never rewrite the file.** This keeps your notes and anything the app doesn't recognize.
3. **One check covers every format mistake.** After an edit the text is parsed again and compared with the intended result. That's safer than listing forbidden characters: today's Fix a Name still accepts "#1 fan", which the file reads as a heading.
4. **All rules live in `DictationCore`** with tests. The window only shows results.
5. **Move this ahead of `text-accuracy`.** The capability map has it inside `interface`; it becomes its own module, `vocabulary-editor`, next in line.

## Risks

| Risk | Impact | What we do |
|---|---|---|
| Menu bar apps have no Edit menu, so ⌘V may not work in the window. Dictating into it needs ⌘V too | High | Settle it first in Task 2 |
| The window opens behind other apps | Medium | Same check in Task 2 |
| Your real vocabulary is damaged during testing | High | Tests use temporary files only; Task 6 copies the real file before the first install |
