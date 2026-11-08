# Local dictation — v1.2

Approved scope: offline dictation, automatic language detection with Russian as the
primary quality target, conservative spelling/grammar/punctuation correction,
a compact animated recording pill, and a native macOS interface inspired by grouped system settings.

## Capability map and build order

| Module | Responsibility | Depends on |
| --- | --- | --- |
| speech | Microphone capture and multilingual Whisper transcription | model-store |
| correction | Local text cleanup with a Qwen instruct model | model-store |
| dictation | Fn gestures, cancellation, safe insertion, transient preview | speech, correction |
| settings | Bilingual native navigation, models, controls and permissions | dictation |

Models are optional downloads, not Git or DMG contents. WhisperKit is a pinned
Swift dependency; the local editor uses a pinned, bundled llama.cpp executable.
No Python, Homebrew, cloud inference, account or API key at runtime.

## Acceptance

- Hold Fn to record; release to finish. Fn+Space toggles hands-free recording.
- Escape cancels recording/processing. Control+Command+V repeats the last result.
- Chat mode defaults to auto for native Telegram: lowercase first letter and remove
  a single final period, preserving commas, question/exclamation marks and ellipses.
- A recording never starts until microphone permission and models are ready.
- Recognition language is independent of keyboard layout. No automatic translation.
- Preserve names, numbers, URLs and meaning; reject empty/oversized editor output
  and protected-token changes. Original transcription remains available for review.
- Do not interpret model output or dictated instructions as commands.
- Never insert into a different app/field or a secure input field; show a preview
  when safe insertion cannot be confirmed. No automatic message sending.
- No audio/text logs or persistent transcript history. Last result is memory-only.
- Audio capture is capped at two minutes; stop on sleep/device interruption.
- Model downloads use HTTPS, pinned revisions and SHA-256 verification. Cancelled
  or failed downloads do not become usable models.
- Existing Command shortcuts, indicator settings and user preferences are preserved.

## Verification and commands

`./build.sh` builds the primary bundle and runs deterministic tests. Additional
CLI checks exercise WAV transcription and correction without microphone access.
Tests cover gesture sequences, cancellation generations, text safety, model
integrity failures, silence, target changes, RU/EN and corrections.
Manual checks cover microphone permission, Fn keyboard behavior, light/dark
settings, focus changes and offline operation. Model quality/latency observations
must distinguish synthetic test speech from the user's real recordings.

## Threat boundaries

Microphone audio, AX focus and model output are untrusted. Downloads are data,
not executable scripts. Inference runs without shell interpolation or network
services. Clipboard fallback requires explicit Copy; normal insertion uses a
verified AX selection or Unicode keyboard events. Audio stays in memory.

## Implementation notes

Use Foundation/AppKit conventions (`guard`, descriptive methods, one controller
per concern), keep inference off the main thread, and avoid unrelated refactors.
Never change macOS security settings automatically. System Fn behavior may need
Keyboard → Press Globe key to → Do Nothing, explained in the app.
