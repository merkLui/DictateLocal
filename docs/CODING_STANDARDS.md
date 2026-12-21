# Coding standards

How code in DictateLocal is written. [ARCHITECTURE.md](ARCHITECTURE.md) explains how the parts fit together, and [AGENTS.md](../AGENTS.md) has the commands and the rules a change must not break.

## Where code goes

- Logic that does not need AppKit goes into `DictateCore` and gets a test. The app target has no tests, so keep it thin: it wires the system (keyboard, microphone, windows, Accessibility) to the logic.
- One main type per file, named after it. Small types that only make sense together may share a file.
- Prefer small files. Split one when it passes about 400 lines, along a topic, the way `AppDelegate` is split into extensions.
- Extend an existing type before adding a new layer. A protocol needs at least two real implementations.

## Swift

- The targets use the Swift 5 language mode on the Swift 6 compiler. New code adds no concurrency warnings.
- Prefer an `actor` for shared mutable state in `DictateCore`. The state of the app target belongs to the main thread.
- Use `guard` for early exits and keep the main path unindented.
- Use an `enum` with exhaustive `switch` statements for choices, without `default`, so the compiler lists every place a new case needs.
- No force unwraps or `try!`, except where failure is impossible by construction, such as a Core Foundation cast right after its type check.
- Four spaces, no semicolons, and names that read as sentences: `whenRewritable(to:)`, `stopWaitingForTarget()`.

## Comments

- Comments say why, or name a constraint the code cannot show: "The last word is often still being spoken while the key goes up."
- Document a type or function when its contract is not obvious from the signature. Do not repeat the code in words.
- Comments describe the code as it is. History belongs in the commit message.

## Errors and fallbacks

- The user's words come first. When cleanup, network or a target field fails, deliver the transcript as dictated or offer it for copying.
- Check again right before anything irreversible, such as deleting text or posting keystrokes, because the focus can change in between.
- Log what went wrong with `perfLog`, but never the dictated text outside the privacy setting.

## Tests

- Swift Testing, one suite per type in `Tests/DictateCoreTests`. Test names state the behavior: "An unloaded model refuses to load again".
- Use `arguments:` for tables of inputs instead of copied tests.
- A bug fix in `DictateCore` comes with a test that failed before.
- Tests need no network, no downloaded model and no permissions. Use `DictateBench` for anything that does.

## User interface

Follow Apple's System Settings: grouped forms, native controls and short labels. Explanations go into an info button, not into grey text under a row. AGENTS.md has the exact rule.

## Dependencies and commits

- A new dependency needs a reason and a license compatible with Apache 2.0, and goes into `THIRD_PARTY_NOTICES.md`. Pins are deliberate; read the comment in `Package.swift` before you change one.
- Conventional Commits, one topic per pull request. The body explains why.
