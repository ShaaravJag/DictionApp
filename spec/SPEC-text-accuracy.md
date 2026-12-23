# Spec: text-accuracy — V1

Status: implemented 2026-12-23, except criterion 6 (see Results)
Module: `text-accuracy` in [capability-map.md](capability-map.md)

## Objective

What gets pasted should be what the user meant, without fixing it by hand. The speech model already gets most sentences right. Many of the remaining mistakes are made afterwards, by our own text rules, or are ones a rule could repair.

This module fixes the mistakes found by measuring, and then measures the user's own voice, because synthetic voices can't show how well names and spoken commands work for them.

## Current Behavior

Measured 2026-12-23: 174 phrases, spoken by two synthetic voices, through Parakeet Ultra and then `TextFormatter` in its Standard settings.

| Said | Speech model writes | We paste | Whose mistake |
|---|---|---|---|
| wake me up at five thirty | `5.30` | `5.30` | model; no rule repairs it |
| I went to the ER last night | `the ER last night` | `the last night` | ours |
| the screw is ten mm wide | `10 mm wide` | `10 wide` | ours |
| I always use the Oxford comma | correct | `the Oxford,` | ours |
| it was a difficult period for us | correct | `a difficult. For us` | ours |
| a brand new line of shoes | correct | `a brand` / `Of shoes` | ours |
| two thirds of the class | `two-thirds` | `2-thirds` | ours |
| I was, uh, wondering | `I was, uh, wondering` | `I was, wondering` | ours |

Every clock time said without a.m. or p.m. came out as `5.30` or `530`, never `5:30`.

Some mistakes listed earlier don't happen with this model, which already writes `3.2.1`, `5551234`, `08691` and `December 23rd`. They are not part of this module.

## Requirements

The examples are the requirement: each becomes a test, using what the model really writes as the input. When a rule can't tell, it leaves the model's text alone.

### A1. Clock times
`5.30` becomes `5:30` when the words around it say it's a time, in Standard and Casual.

| Model writes | Should be |
|---|---|
| Wake me up at 5.30. | Wake me up at 5:30. |
| 5.30 works for me. | 5:30 works for me. |
| Can we meet Tuesday 4.15? | Can we meet Tuesday 4:15? |
| The 3.30 meeting got moved. | The 3:30 meeting got moved. |
| From 4.30 to 5.45. | From 4:30 to 5:45. |
| Practice is 5.30 to 7. | Practice is 5:30 to 7. |
| The bus leaves at 10.05. | The bus leaves at 10:05. |

These must not change: `The pH is 5.15`, `Pi is 3.14`, `My GPA is 3.45`, `5.3 seconds`, `4.25%`, `$2.50`, `version 3.2.1`, `It went up from 2.15 to 3.25`, `the rate is 3.30 now`.

`530` stays as it is: "let's do five thirty" and "page five thirty" come out the same.

### A2. Filler words
- `ER` in capitals is kept, and so is `mm` after a number.
- "ah" is kept when it's what someone says: `The dentist told me to say ah.`
- `Hm` is removed, as `Hmm` is today.
- `Mm-hmm` and `Uh-huh` are never cut in half.
- Removing a filler doesn't leave a comma after a word nobody pauses after, such as "was" or "the": `I was, uh, wondering` → `I was wondering`. Elsewhere the comma stays, as today: `eggs, uh, milk` → `eggs, milk`, and `I think, uh, we should go` → `I think, we should go`.

### A3. Command words used as ordinary words

| Said | Should be |
|---|---|
| I always use the Oxford comma | unchanged |
| there's a missing comma here / remove that extra comma / you forgot the second comma | unchanged |
| it was a difficult period for us / it's been a rough period | unchanged |
| a quiz in third period / the Jurassic period / the rebate period ended | unchanged |
| a brand new line of shoes / our exciting new line of shoes | unchanged |

The commands still work: `I'm done period`, `Hi John comma`, `That's the plan period`, `first point new line second point`, `buy eggs comma milk comma and bread`. Where a phrase could be either, the command wins, as it does today.

### A4. Small numbers
- Fractions stay words: `two-thirds`, `three quarters of an hour`.
- "zero" meaning "no" stays a word: `zero chance`, `zero reason to go`.
- Both halves of a pair match: `1 in 5 people`, not `One in 5 people`.
- Other numbers still become digits, as the menu setting says ("six → 6").

### A5. Measure the user's own voice
- One command guides the user through reading about 40 sentences aloud, once, in about five minutes. They cover times, fillers, spoken commands, everyday sentences, and names from the user's vocabulary.
- Another command runs those recordings through the model and the rules, and shows what was right, what was wrong, and a score for each group. It can be repeated after any change, or to compare speech models.
- Recordings and detailed results stay in `~/Library/Application Support/DictionApp/Voice Test/`, outside the repository. One command deletes them.
- Only scores are written down in this spec. Mistakes found this way that need new rules are listed for the user, not fixed silently.

This is the only time DictionApp's tools save audio. The app itself still never does.

## Commands

As in `SPEC-baseline.md`, plus one new script:

```bash
scripts/voice-test.sh record    # read the sentences aloud; asks for the microphone once
scripts/voice-test.sh           # score the recordings
scripts/voice-test.sh delete    # delete the recordings and results
```

## Project Structure

- `Packages/DictationCore/Sources/DictationCore/`: the rules, in the files that hold them now (`TextFormatter`, `SpokenPunctuation`, `SpokenNumbers`).
- `Packages/DictationCore/Tests/`: one test per example above.
- `scripts/voice-test.sh`: the voice test. Its general sentences are in the repository; the names are read from the user's vocabulary when it runs.

## Code Style

As in `SPEC-baseline.md`. Each rule's comment gives one example it changes and one it must leave alone.

## Testing Strategy

- Each fix starts with a failing test that uses the model's real output.
- Every "must not change" example is a test too.
- Before and after: the 174 phrases run through the old and new rules, and every difference is one this spec asks for.

## Boundaries

Everything in `SPEC-baseline.md` applies. Also:

- **Always:** keep the order of the text pipeline.
- **Ask first:** changing what an existing test expects; adding a menu setting; using anything heavier than text rules, such as a language model.
- **Never:** commit a recording, a detailed voice test result or a name from the vocabulary; save audio from normal dictation.

## Success Criteria

1. Every example in A1 to A4 passes as a unit test, including the ones that must not change.
2. All 188 existing unit tests pass without being edited.
3. In the 174-phrase comparison, nothing changes that this spec doesn't ask for.
4. `scripts/check.sh --models` still shows 0 of 90 everyday sentences damaged and at least 9 of 22 names fixed.
5. The rules add less than 5 ms to a 200-word dictation.
6. The user's voice is scored before and after A1 to A4, and no group scores lower afterwards.

### Results (2026-12-23)

| # | Result |
|---|---|
| 1 | Every example passes, in tests that failed before each fix |
| 2 | All 188 earlier tests pass unedited |
| 3 | 49 of the 194 texts the model wrote were wrong before. All 49 are fixed, and the other 145 are unchanged |
| 4 | 0 of 90 everyday sentences damaged, 9 of 22 names fixed |
| 5 | All the rules together take about 2 ms for 200 words |
| 6 | Not measured. The user tried the installed app, said it works, and set the recordings aside |

Comparing the old and new rules on 120 more sentences found several side effects, each fixed with a test first. Known limits:

- An amount said without "dollars" can become a time: "the tip was four thirty" → `4:30`.
- "At four twenty people showed up" is now read as a time (`4:20`), because of "at".
- Without a clue, a time stays as the model wrote it: "between 1.15 and 1.45".

## Out of Scope (Deferred)

- `530` for "five thirty": the text alone doesn't say which was meant.
- A period after a filler is lost ("Yeah, um. Let's go." → `Yeah, Let's go.`). Found during the final check; it was there before.
- Email addresses and web links ("jane at example dot com"): worth its own look.
- Ordinals and dates written as words ("December twenty third"): Ultra already writes `23rd`. The other speech models might not.
- "comma" misheard as "Kama" or "Comet": seen with synthetic voices only. The voice test will show whether it happens to the user.
- Rewriting sentences, removing false starts, or anything else that needs a language model.

## Decisions

Approved by the user on 2026-12-23:

1. **Small numbers stay digits** ("two of my friends came" → `2 of my friends came`), as the menu setting says. Fractions and "zero" meaning "no" are the exceptions in A4.
2. **Recordings for the voice test (A5) are saved** on this Mac only, outside the repository.
