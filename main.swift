import Cocoa
import WhisperKit
import Darwin
import Carbon
import ApplicationServices

if CommandLine.arguments.contains("--apply-icon") {
    guard let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
          let image = NSImage(contentsOf: url),
          NSWorkspace.shared.setIcon(image, forFile: Bundle.main.bundlePath, options: []) else { exit(1) }
    exit(0)
}

// Observe events only; never suppress or synthesize keystrokes.

func sources() -> [TISInputSource] {
    TISCreateInputSourceList(nil, false).takeRetainedValue() as! [TISInputSource]
}
func stringProperty(_ source: TISInputSource, _ key: CFString) -> String? {
    guard let p = TISGetInputSourceProperty(source, key) else { return nil }
    return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
}
func languages(_ source: TISInputSource) -> [String] {
    guard let p = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else { return [] }
    return Unmanaged<CFArray>.fromOpaque(p).takeUnretainedValue() as? [String] ?? []
}
func selectable(_ source: TISInputSource) -> Bool {
    guard stringProperty(source, kTISPropertyInputSourceCategory) == (kTISCategoryKeyboardInputSource as String) else { return false }
    guard let p = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsSelectCapable) else { return false }
    return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(p).takeUnretainedValue())
}
func choose(_ language: String, force: Bool = false) {
    let available = sources().filter { selectable($0) && languages($0).contains(where: { $0 == language || $0.hasPrefix(language + "-") }) }
    let current = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
    // An explicit Command request must reach TIS even if this background app's
    // current-source snapshot already matches; a Save panel may use another one.
    if !force, languages(current).contains(where: { $0 == language || $0.hasPrefix(language + "-") }) { return }
    guard let target = available.first else { NSLog("CMD En-Ru: no enabled source for %@", language); return }
    let status = TISSelectInputSource(target)
    if force { NSLog("CMD En-Ru: explicit source %@ status %d", language, status) }
    if status != noErr { NSLog("CMD En-Ru: selection failed: %d", status) }
}

if CommandLine.arguments.contains("--list") {
    for source in sources() where selectable(source) {
        print("\(stringProperty(source, kTISPropertyInputSourceID) ?? "?")\t\(languages(source).joined(separator: ","))")
    }
    exit(0)
}
if CommandLine.arguments.contains("--self-test") {
    func check(_ condition: Bool) { if !condition { fatalError("Self-test failed") } }
    var s = TapState()
    check(s.handle(.flagsChanged, code: 55, flags: CGEventFlags(rawValue: 0x100008), time: 0) == nil)
    check(s.handle(.flagsChanged, code: 55, flags: [], time: 100) == "en")
    _ = s.handle(.flagsChanged, code: 54, flags: CGEventFlags(rawValue: 0x100010), time: 0)
    check(s.handle(.flagsChanged, code: 54, flags: [], time: 100) == "ru")
    _ = s.handle(.flagsChanged, code: 55, flags: CGEventFlags(rawValue: 0x100008), time: 0)
    _ = s.handle(.keyDown, code: 8, flags: .maskCommand, time: 20)
    check(s.handle(.flagsChanged, code: 55, flags: [], time: 100) == nil)
    _ = s.handle(.flagsChanged, code: 55, flags: CGEventFlags(rawValue: 0x100008), time: 0)
    check(s.handle(.flagsChanged, code: 55, flags: [], time: 2_000_000_000) == "en")
    _ = s.handle(.flagsChanged, code: 55, flags: CGEventFlags(rawValue: 0x100008), time: 0)
    _ = s.handle(.leftMouseDown, code: 0, flags: .maskCommand, time: 20)
    check(s.handle(.flagsChanged, code: 55, flags: [], time: 100) == nil)
    _ = s.handle(.flagsChanged, code: 55, flags: CGEventFlags(rawValue: 0x100008), time: 0)
    _ = s.handle(.flagsChanged, code: 54, flags: CGEventFlags(rawValue: 0x100018), time: 20)
    check(s.handle(.flagsChanged, code: 54, flags: CGEventFlags(rawValue: 0x100008), time: 50) == nil)
    check(s.handle(.flagsChanged, code: 55, flags: [], time: 100) == nil)
    var generic = TapState()
    _ = generic.handle(.flagsChanged, code: 55, flags: .maskCommand, time: 0)
    check(generic.handle(.flagsChanged, code: 55, flags: [], time: 200) == "en")
    var combined = TapState()
    _ = combined.handle(.flagsChanged, code: 55, flags: .maskCommand, time: 0)
    _ = combined.handle(.flagsChanged, code: 54, flags: .maskCommand, time: 1)
    check(combined.handle(.flagsChanged, code: 55, flags: [], time: 2) == nil)
    MainActor.assumeIsolated {
        var requests: [String] = []
        LanguageSwitch.enqueue("ru", select: { requests.append($0) })
        LanguageSwitch.cancelPending() // fast typing cancels retries, not the tap
        check(requests == ["ru"])
        LanguageSwitch.enqueue("en", select: { requests.append($0) })
        LanguageSwitch.cancelPending()
        check(requests == ["ru", "en"])
        AppControls.shared.paused = true
        LanguageSwitch.enqueue("ru", select: { requests.append($0) })
        check(requests == ["ru", "en"])
        AppControls.shared.paused = false
    }
    runDictationTests()
    runInputHookTests()
    MainActor.assumeIsolated { runLayoutCorrectionTests() }
    print("All gesture tests passed")
    exit(0)
}

// An explicit live startup regression check. It never consumes keyboard input.
if CommandLine.arguments.contains("--hook-smoke-test") {
    var available = false, faulted = false
    let probe = InputHook(ready: { available = $0 }, deliver: { _, decision in
        if decision.fault { faulted = true }
    })
    probe.update(HookSnapshot(heartbeat: DispatchTime.now().uptimeNanoseconds, paused: true))
    probe.start()
    RunLoop.main.run(until: Date().addingTimeInterval(3))
    probe.stop()
    print("Live input hook: \(available && !faulted ? "passed" : "failed")")
    exit(available && !faulted ? 0 : 1)
}

// Explicit live microphone check: counts frames only, never stores audio.
if CommandLine.arguments.contains("--microphone-smoke-test") {
    let capture = MicrophoneCapture()
    do {
        try capture.start()
        RunLoop.main.run(until: Date().addingTimeInterval(3))
        let running = capture.engineRunning
        let frames = capture.stop().count
        print("Live microphone: \(running && frames > 0 ? "passed" : "failed") · frames=\(frames) · running=\(running)")
        exit(running && frames > 0 ? 0 : 1)
    } catch { print(error.localizedDescription); exit(1) }
}

// Explicit developer checks: synthetic files/text only, never capture the mic.
if let index = CommandLine.arguments.firstIndex(of: "--transcribe-file"), CommandLine.arguments.count > index + 1 {
    let path = CommandLine.arguments[index + 1]
    Task { @MainActor in
        do {
            let samples = try AudioProcessor.loadAudioAsFloatArray(fromPath: path)
            let engine = SpeechEngine()
            if CommandLine.arguments.contains("--warm") {
                let began = Date(); try await engine.prepare()
                print("Model preparation: \(String(format: "%.2f", Date().timeIntervalSince(began)))s")
            }
            let start = Date()
            let (text, language) = try await engine.transcribe(samples, language: nil)
            print("Language: \(language) · \(String(format: "%.2f", Date().timeIntervalSince(start)))s\n\(text)")
            if CommandLine.arguments.contains("--model-diagnostics") { print("Speech state: \(SpeechModels.shared.activity(for: .speech))") }
            exit(0)
        } catch { print(error.localizedDescription); exit(1) }
    }
    RunLoop.main.run(); exit(1)
}
if let index = CommandLine.arguments.firstIndex(of: "--correct-text"), CommandLine.arguments.count > index + 1 {
    let text = CommandLine.arguments[index + 1]
    Task { @MainActor in
        do {
            print(try await LocalEditor().correct(text, vocabulary: ""))
            if CommandLine.arguments.contains("--model-diagnostics") { print("Editor state: \(SpeechModels.shared.activity(for: .editor))") }
            exit(0)
        }
        catch { print(error.localizedDescription); exit(1) }
    }
    RunLoop.main.run(); exit(1)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
// One utility instance across project/Applications copies. Never rename bundles.
let lockFolder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("CMD En-Ru")
try FileManager.default.createDirectory(at: lockFolder, withIntermediateDirectories: true)
let instanceLock = Darwin.open(lockFolder.appendingPathComponent("instance.lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
guard instanceLock >= 0 else { fatalError("Cannot create application instance lock") }
if flock(instanceLock, LOCK_EX | LOCK_NB) != 0 {
    NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "local.cmdlayout.app")
        .first(where: { $0.processIdentifier != getpid() })?.activate()
    exit(0)
}

var eventTap: CFMachPort?
var eventSource: CFRunLoopSource?
var commandState = TapState()
let caretIndicator = CaretIndicator()
func stopEventTap() {
    if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
    if let source = eventSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    eventTap = nil; eventSource = nil; commandState.reset()
}
func startEventTap() {
    guard eventTap == nil, CGPreflightListenEventAccess() else { return }
    let types: [CGEventType] = [.flagsChanged, .keyDown, .keyUp, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel, .leftMouseDragged]
    let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
    // Preserve the original Command observer. Listen-only taps cannot consume
    // input; only this passive observer may re-enable after a system timeout.
    guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
        eventsOfInterest: mask, callback: { _, type, event, _ in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                commandState.reset()
                if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
            } else {
                MainActor.assumeIsolated {
                    if type == .keyDown || [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(type) { LanguageSwitch.cancelPending() }
                    if type == .flagsChanged, [54,55].contains(event.getIntegerValueField(.keyboardEventKeycode)) { LayoutCorrection.invalidatePending() }
                }
                if let language = commandState.handle(type, code: CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode)), flags: event.flags, time: event.timestamp) {
                    MainActor.assumeIsolated { LanguageSwitch.enqueue(language) }
                }
                let input = KeyInput.capture(type, event)
                DispatchQueue.main.async {
                    if [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(type) { _ = LayoutCorrection.handle(input) }
                    caretIndicator.interaction()
                }
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: nil), let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { return }
    eventTap = tap; eventSource = source
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
}
AppControls.shared.retryTap = startEventTap
AppControls.shared.start()
MainActor.assumeIsolated {
    DictationController.shared.showSettings = { AppControls.shared.showDictation() }
    DictationController.shared.start()
    DictationKeys.shared.start()
}
startEventTap()
if CommandLine.arguments.contains("--setup") || eventTap == nil { AppControls.shared.showSettings() }
caretIndicator.start()
if CommandLine.arguments.contains("--about") {
    DispatchQueue.main.async { AppControls.shared.about() }
}
app.run()
