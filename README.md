# DictionApp

A free, fully local Wispr Flow–style dictation app for macOS. Hold the 🎤 key, talk naturally, and let go. Punctuated text then appears in whatever app you're typing in.

- **Speech-to-text:** Parakeet (via [FluidAudio](https://github.com/FluidInference/FluidAudio)) on the Apple Neural Engine. Nothing leaves your Mac.
- **Hotkey:** the MacBook's 🎤 button (not F5, which keeps working as fn + 🎤). It's remapped to F18 while the app runs, leaving other key remaps alone. Fn, right ⌥ and right ⌘ can be chosen instead.
- **Insertion:** clipboard + ⌘V, after which your previous clipboard is restored.

## Use

| Action | What happens |
|---|---|
| Hold 🎤, speak, release | Text is pasted at the cursor |
| Double-tap 🎤 | Hands-free mode. Tap again to finish |
| Esc while recording | Cancel |
| Press again while it's transcribing | Records the next one. Text is pasted in the order you spoke |

If a transcription fails, **Retry Last Dictation** in the menu tries the same recording again. It's kept in memory only.

The menu bar icon has: last dictation (paste/copy), hotkey choice, microphone, computer audio, meeting transcripts, speech model, filler-word removal, spoken punctuation, smart spacing, per-app writing style, words and names, contact names, sounds, launch at login.

## Microphone and computer audio

- **Microphone** (menu) picks one input. If it isn't connected, the Mac's default is used and the menu says so.
- **Include Computer Audio** also records what the Mac is playing, in dictation and in meetings. It needs the **System Audio Recording** permission.

## Meeting transcripts

Menu → **Start Meeting Transcript** transcribes until you stop it. With computer audio on, lines are labelled Me (your mic) and Them (the Mac's audio).

- Saved as Markdown in `~/Documents/DictionApp Meetings/`, line by line as people speak, then tidied when you stop.
- If a microphone or speaker connects or disconnects, recording carries on with the new one.
- Audio is never saved. Dictation is paused during a meeting, and quitting saves the transcript first.
- Let people know you're recording.

## Formatting

- **Automatic punctuation** comes from the speech model.
- **Spoken punctuation** works on top of it: say "comma", "period", "question mark", "exclamation point", "colon", "semicolon", "new line", "new paragraph", "open/close quote", "open/close paren", "em dash", or "dot dot dot". In ordinary sentences they stay words ("the Oxford comma", "a difficult period").
- **Smart spacing & capitalization** reads the text around the cursor (via Accessibility). It adds the space after the previous sentence and lowercases when you're mid-sentence. For apps that hide their text, it remembers what it last pasted.
- **Numbers as digits** (every app): six → 6, twenty five → 25, three a m → 3am, three thirty p m → 3:30pm, five dollars and fifty cents → $5.50, ten percent → 10%, three point five → 3.5, twenty twenty six → 2026, five million → 5 million. Times without a.m. or p.m. are written 5:30 when the words around them say it's a time. "one" stays a word unless it's clearly a number ("no one", "one more thing", but "1 in 5"). Fractions ("two-thirds") and "zero chance" stay words. Ordinals (first, second) stay words.
- **Per-app styles:** Casual (all lowercase, acronyms kept, only the punctuation you say) is preset for Messages. The model's own commas, periods and question marks are removed there; "comma", "question mark", "period" still work. Any app can be set from the menu.

## Your vocabulary

Click DictionApp in the menu bar, then **Words & Names…**. Type a word, press Return, and it works from your next dictation.

- **Names** are used in every app. Add what a name comes out as ("Sharav") if it's still misheard.
- **Slang** is used only in apps set to Casual.
- **Swaps** always write one thing instead of another ("teh" → "the").

The window shows what it heard last time: click a word it got wrong to fill it in. Click an entry to change it. Nothing you type can break the file: each change is read back first, and saved only if it says exactly what you meant.

It's all kept in `~/Library/Application Support/DictionApp/Vocabulary.md`, which you can still edit by hand (**Open as a Text File…** in the window). It reloads as soon as you save.

```markdown
## Words          names, places, brands. Every app.
Anirudh | Anirud      ← after the | : what it comes out as; always swapped back

## Slang          only in Casual apps (Messages)
fuh

## Replacements   every app
gonna -> going to
```

- Words and names are **listened for**: a second small model (Parakeet CTC 110M, ~100 MB, downloaded once) checks the audio for your terms and fixes near-misses ("Sharav" → "Shaarav"). It only runs when the transcript has something close to one of your terms (~+80 ms).
- **Use Contact Names** (menu) adds first, last and nicknames from Contacts that the dictionary doesn't know (Indian and unusual names, uncommon spellings). Phonetic names in Contacts are used as hints. Stays on this Mac and refreshes when Contacts changes.
- Short slang that sounds like a common word ("fuh" vs "for") can't be told apart by sound. Use a swap (`fuh | for`) if you want it.

## Build & install

```bash
scripts/install.sh      # check, Release build → /Applications/DictionApp.app
```

If a check fails, the installed app is left alone. The version it replaces is kept in `build/previous/`.

The first launch downloads the speech model (~600 MB, one time) and asks for **Microphone** and **Accessibility** access.

## Layout

```
Packages/DictationCore/   shared engine (audio, transcription, formatting), reused by iOS later
DictionMac/               macOS menu bar app (hotkey, overlay, paste)
project.yml               XcodeGen spec (run `xcodegen generate` after adding files)
```

## Checks

```bash
scripts/check.sh            # formatting, unit tests, app build
scripts/check.sh --models   # the same, plus the real speech models (takes a few minutes)
```

## Test it with your voice

```bash
scripts/voice-test.sh record    # read about 40 sentences aloud (5 minutes; stop and carry on any time)
scripts/voice-test.sh           # what came out wrong, and a score for each kind of sentence
scripts/voice-test.sh delete    # delete the recordings and results
```

The recordings stay on this Mac, in `~/Library/Application Support/DictionApp/Voice Test`. This is the only thing that ever saves your voice: normal dictation doesn't.
