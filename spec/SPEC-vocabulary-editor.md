# Spec: Vocabulary Editor

Status: approved 2026-12-22

## Objective

Add a name, a slang word or a swap in a few seconds, without seeing or being able to break the file's format.

Today the menu can't add slang at all, and **Fix a Name…** can't add a name without also giving a mishearing. Anything else means editing `Vocabulary.md` by hand.

## Requirements

### V1. One window
- Click DictionApp in the menu bar, then **Words & Names…** near the top of its menu, and the window opens. There is no keyboard shortcut. It replaces **Fix a Word…**, **Fix a Name…** and **Open Vocabulary File…**.
- It has three lists: **Names** (every app), **Slang** (Casual apps only) and **Swaps** (always write one thing for another). Each says in one line what it's for.

### V2. Adding takes one line
- Type a word and press Return. It's saved at once, works from the next dictation, and the cursor is ready for another.
- "Also heard as" is optional for names and slang. Swaps need both boxes.
- Adding a word that's already there adds the new spelling to it instead of making a second entry.
- A spelling can belong to only one entry. The window names the entry that already has it.
- macOS doesn't rewrite what you type ("omw" stays "omw").

### V3. Changing and removing
- Click an entry to edit it, or delete it. **Undo** brings back the last change.

### V4. Start from a mistake
- The window shows what the speech model heard last time, before swaps and formatting ("four", not "4"), so a fix for a clicked word is always found. Clicking a word fills in what was heard and keeps spellings you typed.

### V5. The format can't break
- Every change is checked before saving: the new file is read back and must contain exactly the intended change. Otherwise nothing is saved and the window says why.
- Notes, headings, blank lines and order stay as they were.
- Changes are made to the file as it is now, so edits made in another app at the same time are kept.

### V6. Help with surprises
- A mishearing that's an everyday word ("for") shows a warning first, because every "for" would change. Swaps don't ask: always changing it is what a swap is for.
- If a line written by hand can't be used, the window shows it.

## Boundaries

Everything in `SPEC-baseline.md` applies. Also:

- **Never:** change the vocabulary format, log the words, or use the real vocabulary file in a test.

## Success Criteria

1. Tests add, change and remove entries in all three lists, and the rest of the file stays the same, byte for byte.
2. Tests try text that would break the format (`#1`, `> x`, `- x`, `a | b`, `x -> y`, line breaks), and the file is never damaged.
3. With the window open on Slang, adding a word takes only typing and Return.
4. By hand in the real app: pasting and dictating into the window work, and a new word is used in the next dictation.

## Results (2026-12-23)

| Criterion | Result |
|---|---|
| 1. The rest of the file is unchanged | Passed: unit tests, all three lists |
| 2. Format-breaking text | Passed: 33 awkward texts in 4 files, saved exactly or refused |
| 3. Adding takes typing and Return | Passed: tested in the real window with a temporary file |
| 4. By hand in the installed app | Passed: the user fixed a misheard word, and dictated a name into the window |

A code review then found six problems, all fixed: text replacement, clicked words that were never found, one spelling saved for two names, a dictation that could be lost, typed spellings erased by a click, and a half-typed word cleared by minimizing.

Also fixed: a line with only `|` in the vocabulary file crashed the app at launch.

## Out of Scope (Deferred)

- Names with a period or colon ("St. John"): the file format can't hold them, and changing it is a separate decision.
- A keyboard shortcut for the window: not wanted.
- Adding words by voice, importing lists, and syncing.
- The rest of the `interface` module: settings window and dictation history.
