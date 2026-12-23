# Implementation Plan: Text Accuracy

Source spec: [SPEC-text-accuracy.md](../../spec/SPEC-text-accuracy.md) · Tasks: [todo.md](todo.md)

It has its own folder because `tasks/todo.md` still has some of the baseline's manual checks open.

## Overview

Pin down what every measured phrase does today, build the voice test, then fix one kind of mistake at a time. The app stays usable after every task.

```
1 phrase tests ─┬→ 4 clock times → 5 fillers → 6 command words → 7 small numbers ─┐
                │                                                                 ├→ 8 final check
2 record → 3 score → (the user records, about 5 minutes) ─────────────────────────┘
```

Tasks 4 to 7 go one after another because they share files and the phrase tests. They don't wait for the recordings.

## Decisions

1. **The 174 phrases become a test first.** It lists what the model wrote and what we paste today, mistakes included. Each fix then changes only the lines it's meant to, so a side effect shows up as an unexpected change.
2. **Rules stay where they are.** Clock times and small numbers go in `SpokenNumbers`, fillers in `TextFormatter`, command words in `SpokenPunctuation`. The pipeline order doesn't change.
3. **Clock times follow the "Numbers as Digits" setting**, like the other number rules.
4. **Look at nearby words, with short word lists.** It's fast, predictable and easy to correct. No language model and no new dependency.
5. **The voice test is a separate small tool** in the `DictationCore` package. It uses the same model and rules as the app, but isn't part of the app, which still never saves audio.
6. **It saves what the model wrote.** Old and new rules can then be compared without recording again, even if the recording happens after some fixes.
7. **It reads `Vocabulary.md` but never changes it**, and doesn't use Contacts.

## Risks

| Risk | Impact | What we do |
|---|---|---|
| A real decimal turns into a time ("pH is 5.15") | High: wrong and easy to miss | Needs a time word, a range or a round ending such as `.30`; number words such as "rate" or "GPA" block it. Every "must not change" example is a test |
| A spoken command stops working | High | All existing tests stay as they are; the command wins when unsure |
| macOS doesn't let a script use the microphone | Medium | Settle it first in Task 2. If the app's Terminal panel can't, use the Terminal app |
| A recording or a name reaches the public repository | High | Everything is saved outside the project; the final check scans the commits |
| The rules fit synthetic voices only | Medium | The voice test shows it, and new kinds of mistakes come back to the user as a list |
