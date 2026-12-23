# Changelog

All notable changes to DictateLocal are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Changed

- The text appears about 0.3 to 0.4 seconds sooner after you stop dictating in a quiet room. The recording now ends as soon as you are silent instead of always 0.4 seconds later. If you are still speaking or there is background noise, it waits up to 0.4 seconds as before, so the last word is kept.

## [0.3.2] - 2026-12-23

### Changed

- Cohere Transcribe Large finishes much sooner after a pause, because it gets ready while you speak. After four minutes without dictating, a short sentence is there in about 0.1 instead of 1 second. The text stays the same.

## [0.3.1] - 2026-12-22

### Changed

- Cohere Transcribe Large finishes long dictations much sooner, because it already works on them while you speak. After three minutes of speech the text is there in about 0.7 instead of 4 seconds. The text stays the same.

## [0.3.0] - 2026-12-22

### Added

- Cohere Transcribe Large as an optional speech model. It is the most accurate one in our tests and about as fast as Nano in short dictations, but it is a 2.1 GB download and uses up to 2.1 GB of memory.

### Changed

- Improving text on the Mac now uses Enconvo Tidy 1 instead of Spokenly Cleanup. In our German and English test sentences it made fewer mistakes, and it is a smaller download. If the improvement was on, the new model downloads after the update, and the old one is deleted.
- Improving text on the Mac now also handles self-corrections: "on Tuesday, no, on Wednesday" becomes "on Wednesday". Before, a check kept such sentences as spoken. The check still rejects results that add or change words.
- Cohere Transcribe Nano finishes long dictations much sooner, because it already works on them while you speak. After five minutes of speech the text is there in about 0.6 instead of 5 seconds. The text stays the same.
- Inserting the finished text is about 0.1 seconds faster when the target app is already in front.
- The first text improvement after starting the app no longer takes longer than the following ones.

### Fixed

- The app no longer keeps a little memory for every key pressed on the Mac.

## [0.2.0] - 2026-12-22

### Added

- Cohere Transcribe Nano as a third speech model. It inserts the text when you stop, like Parakeet Ultra, and made the fewest mistakes in our tests, above all with background noise.

### Fixed

- In apps that do not report their selected text or store umlauts as two characters, the dictated text no longer stays selected after an improvement, where the next keystroke would have deleted it (since 0.1.2).

## [0.1.2] - 2026-12-21

### Fixed

- Improved text replaces the dictated text in one step instead of deleting it character by character and typing it again.

## [0.1.1] - 2026-11-07

### Fixed

- Granting Input Monitoring opens System Settings when macOS no longer shows its prompt, for example after an earlier denial or an install with a different signature. Before, nothing happened.

## [0.1.0] - 2026-11-07

First public release.

### Added

- Dictation into any app from the menu bar with a configurable shortcut: hold to talk, tap to start and stop, or both.
- On-device speech recognition with NVIDIA Nemotron (types while you speak) or Parakeet Ultra (inserts the text when you stop).
- Live typing in Chromium-based browsers.
- Optional text improvement on the Mac with Spokenly Cleanup and rule-based list formatting, or online with Claude Haiku using your own Anthropic API key, with adjustable reasoning and an editable prompt.
- Vocabulary replacements for words the model keeps getting wrong.
- Settings in the style of System Settings, with info buttons that explain each option, including disk and memory use per model.

[Unreleased]: https://github.com/merkLui/DictateLocal/compare/v0.3.2...HEAD
[0.3.2]: https://github.com/merkLui/DictateLocal/compare/v0.3.1...v0.3.2
[0.3.1]: https://github.com/merkLui/DictateLocal/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/merkLui/DictateLocal/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/merkLui/DictateLocal/compare/v0.1.2...v0.2.0
[0.1.2]: https://github.com/merkLui/DictateLocal/compare/v0.1.1...v0.1.2
[0.1.1]: https://github.com/merkLui/DictateLocal/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/merkLui/DictateLocal/releases/tag/v0.1.0
