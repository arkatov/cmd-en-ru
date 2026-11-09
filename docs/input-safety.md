# Input safety — v1.3.4

## Audit finding

A filtering Quartz event tap used the main run loop for keyboard and mouse
button events. The same thread performed synchronous Accessibility, spelling,
pasteboard and audio operations. A delayed RPC could therefore delay delivery
of global input. Automatically re-enabling a timed-out tap could repeat that
condition. This is a concrete architectural hazard; it does not establish a
kernel-level cause for any particular forced reboot without a hang trace.

## Enforced boundary

- Command+Option+Escape (Force Quit) is always passed through, including while
  recording or assigning a shortcut. Plain Escape alone cancels dictation.
- The filtering tap subscribes only to keyboard events. Mouse clicks are never
  filtered. Command switching/caret interaction retains the original listen-only
  main-loop observer. It cannot suppress input and may safely re-enable itself
  after a system timeout. It is separate from the filtering hook and its fault.
- Filtering runs on a dedicated run loop. Its callback performs only pure gesture
  routing and asynchronous delivery to the UI. No Accessibility, AppKit IPC,
  preferences, pasteboard access or synchronous dispatch to main is allowed.
- Main-queue routing deliveries are bounded to 32. Saturation passes events
  through rather than accumulating work.
- Snapshot reads use a try-lock. Contention passes input through; the callback
  never waits for a lock owner.
- Main updates a monotonic heartbeat every 50 ms. At more than 150 ms old,
  routing passes all input through and resets gesture state. Queued stale start/edit actions
  are discarded when the UI resumes. Unrelated stale input never cancels audio;
  explicit Fn releases and cancellation actions still reach the controller.
- A system timeout/user-disable latches the filtering hook off. Background
  permission polling cannot re-arm it. A restart is required.
- Focused AX elements have a 30 ms messaging timeout; caret queries use 25 ms.
  Caret geometry is queried on its serial worker, without synchronous AX observer
  registration on main. This timeout bounds each RPC, not the entire operation.
- Caret polling and insertion reuse the controller’s permission snapshot instead
  of querying the privacy service on every frame or keystroke.
- Startup does not prompt for Accessibility. Permissions are opened explicitly
  from Settings. No privacy database is edited or reset.
- Event data contains only key codes/modifiers for routing, not a typed-text log.

## Verification and limits

`--self-test` checks ordinary Fn/shortcut routing, 10,000 stale-heartbeat input
pairs, mouse passthrough with shortcut-like flags, latched timeout faults, and
50,000 background routing calls while the CLI main thread waits. These tests do
not install a global tap or deliberately freeze the user's desktop.

`--hook-smoke-test` separately creates a real filtering tap for three seconds
with routing paused (all events pass), services its run loop, and fails if startup
or a system-disable fault occurs. Startup must attach the source directly without
a disable/re-enable cycle. A passing startup check does not replace live shortcut
and text-insertion checks in another application.

A slow Accessibility server can still delay this app's UI temporarily. The
keyboard filter is designed to stop intercepting in that situation; the tests
are not a guarantee against unrelated OS, driver or WindowServer hangs.

## Dictation regression checks — v1.3.4

- Reproduced cancellation by unrelated input after a stale heartbeat in the old
  router; the revised router passes that case and still delivers Fn release.
- Lifecycle diagnostics isolated a real startup configuration notification while
  the microphone was already running. A running capture must survive that
  notification; another audio engine must not interrupt it.
- `--microphone-smoke-test` captured 46,255 frames over three seconds with the
  engine still running. It retains no recording or transcript.
- The installed application's Test dictation remained in Listening after the
  startup notification. Physical Fn, speech, release and automatic insertion
  were then confirmed end to end in TextEdit.

Lifecycle diagnostics contain phase names, boolean states and cancellation
reasons only, never recorded samples or recognized text.

## Keyboard spelling checks — v1.3.5

- Reproduced the previous rejection of `jib,rf`; physical EN punctuation keys
  now participate in RU letter mapping, with source/target dictionary checks.
- Native dictionary tests cover spelling suggestions and all requested joined
  prepositions. Suggestions are bounded to 16 plus the system automatic option;
  edit-cost comparisons are bounded to words of 40 characters.
- Spelling only runs after Space. Exact word matching preserves longer words
  such as `понадобится`; ambiguous equal-cost guesses without a system automatic
  preference remain unchanged. No frequency corpus or additional model is bundled.
- Physical input in a Safari textarea with browser autocorrection disabled
  produced `корова из-за из-под по-над понадобится ошибка` from the requested
  typo/layout examples. Input-hook and real microphone startup checks also passed.
