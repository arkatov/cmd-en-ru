# v1.2 validation

- Release build and built-in Command/Fn gesture and text-safety tests pass.
- Synthetic Russian and English recordings are recognized with automatic
  language detection. Both languages and text correction also pass in a child
  process with network access denied (`sandbox-exec`). This is a smoke test,
  not a measured word-error-rate benchmark on human speech.
- Microphone capture starts after permission; cancellation discards the buffer.
- Project settings and Finder app icon/name/version were inspected visually.
  Existing indicator preferences are preserved.
- Main executable and local editor target macOS 14 / arm64. The local editor's
  linked libraries are all system libraries, with no Homebrew runtime dependency.
- Pinned dependency commits were queried against OSV with no advisories returned.
  SwiftPM has no native audit command; this check does not prove absence of bugs.
- Model files have fixed HTTPS revisions, byte counts and SHA-256 values. No
  models, audio recordings or transcripts are included in the repository or DMG.
- Custom Finder icon metadata is applied after signing, as in previous versions.
  Strict signature validation runs before adding the custom icon; normal
  signature validation then checks the finished primary bundle.

## Limits requiring real-user verification

Global Fn behavior, target-editor insertion and the indicator require renewed
Input Monitoring / Accessibility grants after an ad hoc rebuild. Microphone
permission may also need renewal. Physical-key behavior must be checked on the
user's keyboard after installing the final identical bundle. Long-form, noisy,
soft speech and mixed-language quality need a larger human-speech evaluation.

The editor conservatively rejects numeric/URL changes and large rewrites. These
checks cannot guarantee preservation of every name or nuance. A changed target
or insertion failure shows a copyable result instead of blindly pasting.

Model preparation can be slow on the first recognition. Subsequent synthetic
short-clip recognition took a few seconds on the development Mac. Models are
lazy-loaded; Whisper unloads after inactivity, and the editor process exits after
processing. Model downloads require internet; recognition and correction do not.
