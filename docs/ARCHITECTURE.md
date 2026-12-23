# Architecture

DictateLocal is a single SwiftPM package with three targets:

| Target | Kind | Contents |
| --- | --- | --- |
| `DictateCore` | library | Everything that does not need AppKit: speech models, dictation sessions, text cleanup and the guards that check model output. Covered by `Tests/DictateCoreTests`. |
| `DictateLocal` | executable | The menu bar app: shortcut, microphone, text insertion, HUD and settings. |
| `DictateBench` | executable | A maintainer tool that streams recordings through the models and benchmarks the cleanup. Not shipped. |

`scripts/build-app.sh` wraps the `DictateLocal` binary into `dist/DictateLocal.app` with an `Info.plist`, the icon, the MLX shaders and the license files, and signs it.

## One dictation

```mermaid
sequenceDiagram
    participant Key as HotkeyManager
    participant App as AppDelegate+Dictation
    participant Mic as RecorderManager
    participant Session as DictationSession
    participant Model as SpeechTranscriber
    participant Text as TextIntegrator

    Key->>App: shortcut pressed
    App->>Text: remember the focused app and field
    App->>Mic: start capturing
    loop while speaking
        Mic->>Session: audio buffers
        Session->>Model: queued audio
        Model-->>App: partial transcript (streaming models only)
        App->>Text: type the stable words (LiveText)
    end
    Key->>App: shortcut released
    App->>Mic: stop at silence, at the latest after 0.4 s
    App->>Session: finish
    Session-->>App: final transcript
    App->>App: optional cleanup (Tidy or Claude), guarded
    App->>App: replacements and list formatting
    App->>Text: rewrite the typed text, or paste the result
```

### Recognition

`SpeechTranscriber` is the only interface the app uses for speech. `SpeechModel` lists the models, knows where they are stored and downloads them without loading them. `AppDelegate+Models` keeps exactly one transcriber in memory and switches by unloading the old one first; an unloaded transcriber never loads again.

`DictationSession` connects one recording to the transcriber. It queues audio, so speech captured while the model is still loading is not lost, and it waits for the previous session to finish, so a canceled dictation cannot leak into the next.

#### Two ways to dictate

`SpeechModel.typesLive` tells the two apart, and the user picks the way by picking the model:

| | Streaming | Batch |
| --- | --- | --- |
| Models | NVIDIA Nemotron | Cohere Transcribe Nano and Large, Parakeet Ultra |
| Transcriber | `NemotronTranscriber`, decodes 2.08 s windows and reports partial text | `CohereNanoTranscriber`, `CohereLargeTranscriber` and `ParakeetUltraTranscriber`, collect the audio and return the text once after the user stops |
| At the cursor | Text is typed while the user speaks and corrected at the end | Nothing until the end, then the finished text is pasted once |

The two are kept apart on purpose. Decoding a growing recording again and again with a batch model would produce live text too, but it keeps changing words that are already typed, and running a second model for the final text would double the memory.

Decoding early is fine as long as nothing shows and nothing changes. Nano decodes a long recording in windows of 35 seconds anyway, so `CohereNanoTranscriber` decodes each window as soon as it is full, and only the rest is left when the user stops. Every window is decoded once, from the same audio as at the end, so the text is identical. `CohereLargeTranscriber` does the same with the chunks of its engine, which end at the quietest point between second 30 and 35.

macOS drops Large's weights from memory soon after the last dictation. `CohereLargeTranscriber` therefore runs the engine's own `keepWarm()` about once a second while audio comes in, so they are back before the user stops. A single run at the start is not enough, because they fade again while the user speaks.

Cohere Transcribe Large is the only speech model that does not run through FluidAudio. It uses the engine in `Vendor/cohere-metal`, which maps the weights from disk instead of copying them, so macOS can take that memory back while the model is idle.

To add a batch model, write a transcriber like `CohereNanoTranscriber`, add a case to `SpeechModel` and let the compiler point out the rest. Then update the info button, the README table and `THIRD_PARTY_NOTICES.md`, and compare `DictateBench` output on real recordings: clean speech, background noise, and several short clips.

### Live typing

While Nemotron streams, `LiveText.stablePrefix` holds back the last word, which may still change, and `LiveText.edit` turns the difference between what is typed and what should be typed into deletions and insertions. `TextIntegrator` sends them as keystrokes with `CGEvent` and checks before every few events that the target app and field are still the ones the dictation started in; otherwise it stops typing so keystrokes never land elsewhere.

Chromium-based browsers only expose their text fields through Accessibility after being asked to. `TextIntegrator` sets `AXManualAccessibility` or `AXEnhancedUserInterface` and retries for up to three seconds, then types the text so far.

### Finishing

The last word is often still being spoken while the key goes up, so the microphone stays open after the release. `RecordingTail` ends the recording once the audio up to the release has arrived and its last 150 ms are silent. Buffers hold 100 ms and arrive late, so this takes about 0.1 to 0.2 s even when the speaker is already silent. Silence is judged against the speech and the background of the same recording. If the two are too close, the voice is very quiet or there is less than a second of audio, the recording ends 0.4 s after the release, which is also the limit in every other case.

`ReleaseTiming` writes one log line per dictation (`event=releaseTiming`) with the seconds from the release to the end of the recording, to the finished text and to the moment the target app reads it. `DictateBench <file> --large --release <seconds>` measures the first two on a recording, and `--tail fixed` does it with a fixed tail of 0.4 s.

After release, the final transcript goes through these steps in `AppDelegate+Dictation`:

1. **Cleanup** (optional, one of two):
   - `TidyCleanup`, an MLX model on the Mac. `CleanupGuard` accepts output that leaves words out, such as filler words or the first half of a self-correction ("Tuesday, no, Wednesday"). If the output adds, changes or reorders words, or keeps less than 40 % of them, the transcript stays. Digits are fine for a spoken number.
   - `ClaudeCleanup`, a request to Claude Haiku with the user's key and prompt. `ClaudeCleanup.accepts` rejects answers whose length shows they are a reply rather than a cleanup. Claude also formats lists.
2. **`TextCleanup`** removes hesitation sounds and applies the user's replacements. It is deterministic and cannot invent text.
3. **`ListFormatter`** turns explicit enumerations into lists, unless Claude already did, or the target is a single-line field.

If the text was typed live, `TextIntegrator.whenRewritable` verifies that the field still contains exactly what was typed before replacing it; otherwise the typed text stays. Longer rewrites select the old text from the first difference on (`TailSelection`) and paste over it, so the change shows as one step; fields that do not confirm the selection get the old text deleted first. Text with line breaks is always pasted, because typed line breaks would send chat messages. Pasting uses a lazy pasteboard item, so the user's clipboard is restored right after. The paste follows almost at once if the target has the keyboard focus, and after 0.12 s if it had to be activated first or typed text was just deleted.

## Settings and storage

| What | Where |
| --- | --- |
| Settings | `UserDefaults` of `com.luismerk.DictateLocal`. Keys are defined next to their use, for example in `Settings/SettingsView.swift` and `HotkeyManager.swift`. |
| Anthropic API key | `~/Library/Application Support/DictateLocal/anthropic-api-key`, mode 600. Not in the Keychain, because an app without a stable Apple signing identity would trigger a Keychain prompt after every update. |
| Speech models | `~/Library/Application Support/FluidAudio/Models` |
| Tidy model | `~/Library/Application Support/DictateLocal/Models` |
| Log | `~/Library/Application Support/DictateLocal/performance.log`, exported or cleared under Diagnostics |

The settings window is a SwiftUI `NavigationSplitView`. Each page is an extension of `SettingsView` in its own file. The Model page stacks separate `Form`s, because a grouped form cannot indent its section boxes, and the Improve Text groups are indented under their header.

## Signing and permissions

macOS ties Accessibility, Input Monitoring and Microphone permissions to the app's code signature. An ad-hoc signature changes with every build and loses them; a certificate, even a self-signed one, keeps them. Releases are signed with the project's self-signed "DictateLocal Release" certificate (see [RELEASING.md](RELEASING.md)), and local builds with a "DictateLocal Development" certificate if one exists (see [CONTRIBUTING.md](../CONTRIBUTING.md)). Neither is notarized by Apple, so the first launch of a download needs the user's approval.
