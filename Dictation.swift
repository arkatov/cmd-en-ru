import Cocoa
import AVFoundation
import Combine
import ApplicationServices
import Carbon

@MainActor final class UILanguage: ObservableObject {
    static let shared = UILanguage()
    @Published var russian = false
    func text(_ en: String, _ ru: String) -> String { russian ? ru : en }
}

// Callback runs on the audio thread. Shared audio storage is bounded and locked;
// no UI or inference work is performed in the tap.
final class MicrophoneCapture: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var samples: [Float] = []
    private var amplitude: Float = 0
    private var running = false
    var level: Float { lock.lock(); defer { lock.unlock() }; return amplitude }
    var count: Int { lock.lock(); defer { lock.unlock() }; return samples.count }
    func start() throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0,
              let output = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: format, to: output) else {
            throw DictationError.message("Microphone unavailable / Микрофон недоступен")
        }
        lock.lock(); samples = []; samples.reserveCapacity(16000 * 120); amplitude = 0; running = true; lock.unlock()
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * 16000 / format.sampleRate) + 32
            guard let converted = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: capacity) else { return }
            var supplied = false; var error: NSError?
            converter.convert(to: converted, error: &error) { _, status in
                if supplied { status.pointee = .noDataNow; return nil }
                supplied = true; status.pointee = .haveData; return buffer
            }
            guard error == nil, let values = converted.floatChannelData?[0], converted.frameLength > 0 else { return }
            let frame = UnsafeBufferPointer(start: values, count: Int(converted.frameLength))
            let rms = sqrt(frame.reduce(Float(0)) { $0 + $1 * $1 } / Float(frame.count))
            guard let self else { return }
            self.lock.lock(); defer { self.lock.unlock() }
            guard self.running else { return }
            self.amplitude = rms
            let remaining = 16000 * 120 - self.samples.count
            if remaining > 0 { self.samples.append(contentsOf: frame.prefix(remaining)) }
        }
        do { try engine.start() } catch { input.removeTap(onBus: 0); lock.lock(); running = false; lock.unlock(); throw error }
    }
    func stop() -> [Float] {
        lock.lock(); let wasRunning = running; running = false; lock.unlock()
        if wasRunning { engine.stop(); engine.inputNode.removeTap(onBus: 0) }
        lock.lock(); defer { lock.unlock() }; amplitude = 0
        let result = samples; samples = []; return result
    }
}

struct InsertionTarget {
    let pid: pid_t
    let element: AXUIElement
    let range: CFTypeRef
    static func capture() -> InsertionTarget? {
        guard !IsSecureEventInputEnabled(), AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != getpid() else { return nil }
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        var focus: CFTypeRef?
        guard AXUIElementCopyAttributeValue(ax, kAXFocusedUIElementAttribute as CFString, &focus) == .success,
              let focus, CFGetTypeID(focus) == AXUIElementGetTypeID() else { return nil }
        let element = focus as! AXUIElement
        guard allowed(element) else { return nil }
        var range: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &range) == .success, let range else { return nil }
        return InsertionTarget(pid: app.processIdentifier, element: element, range: range)
    }
    static func allowed(_ element: AXUIElement) -> Bool {
        var subrole: CFTypeRef?; var role: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        guard (subrole as? String) != "AXSecureTextField" else { return false }
        return ["AXTextField", "AXTextArea", "AXComboBox"].contains(role as? String ?? "")
    }
    func insert(_ text: String) -> Bool {
        guard let now = Self.capture(), now.pid == pid, CFEqual(element, now.element), CFEqual(range, now.range) else { return false }
        var settable: DarwinBoolean = false
        if AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &settable) == .success, settable.boolValue,
           AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, text as CFString) == .success { return true }
        // Unicode events do not alter the clipboard and remain independent of layout.
        let units = Array(text.utf16); var index = 0
        while index < units.count {
            var end = min(units.count, index + 180)
            if end < units.count && (0xD800...0xDBFF).contains(units[end - 1]) { end -= 1 }
            let part = Array(units[index..<end])
            guard let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
                  let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) else { return false }
            down.keyboardSetUnicodeString(stringLength: part.count, unicodeString: part)
            up.keyboardSetUnicodeString(stringLength: part.count, unicodeString: part)
            down.flags = []; up.flags = []; down.post(tap: .cghidEventTap); up.post(tap: .cghidEventTap)
            index = end
        }
        return true
    }
}

enum DictationPhase: Equatable { case idle, preparing, recording, transcribing, correcting, result, failed }

@MainActor final class DictationController: ObservableObject {
    static let shared = DictationController()
    @Published var accessibilityGranted = false
    @Published var inputGranted = false
    @Published var microphoneGranted = false
    @Published var keysAvailable = false
    @Published var phase: DictationPhase = .idle
    @Published var level: Float = 0
    @Published var seconds = 0
    @Published var result = ""
    @Published var original = ""
    @Published var detectedLanguage = ""
    @Published var message = ""
    @Published var lastTranscript = ""
    var enabled: Bool { UserDefaults.standard.bool(forKey: "dictationEnabled") }
    var showSettings: (() -> Void)?
    private let engine = SpeechEngine()
    private let microphone = MicrophoneCapture()
    private var editor: LocalEditor?
    private var work: Task<Void, Never>?
    private var holdDelay: Task<Void, Never>?
    private var generation = UUID()
    private var holding = false
    private var handsFree = false
    private var target: InsertionTarget?
    private var targetBundleID = ""
    private var permissionTimer: Timer?
    private var timer: Timer?
    private var began = Date()
    private var observers: [NSObjectProtocol] = []
    private var panel: DictationPanel?
    private var unloadTask: Task<Void, Never>?
    var busy: Bool { [.preparing, .recording, .transcribing, .correcting].contains(phase) }
    var status: String {
        let l = UILanguage.shared
        switch phase {
        case .idle: return l.text("Hold Fn to dictate", "Удерживайте Fn и говорите")
        case .preparing: return l.text("Preparing microphone…", "Подготовка микрофона…")
        case .recording: return l.text("Listening", "Слушаю")
        case .transcribing: return l.text("Recognizing…", "Распознавание…")
        case .correcting: return l.text("Polishing text…", "Исправление текста…")
        case .result: return l.text("Ready to copy", "Готово к копированию")
        case .failed: return message
        }
    }
    func start() {
        panel = DictationPanel(controller: self); updatePanel()
        refreshPermissions()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
            MainActor.assumeIsolated { self.refreshPermissions() }
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.cancel() }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in self.cancel() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { _ in
            Task { @MainActor in if self.phase == .recording { self.cancel() } }
        })
        observers.append(NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in if !self.enabled { self.cancel() }; self.updatePanel() }
        })
    }
    private func refreshPermissions() {
        let ax = AXIsProcessTrusted(), input = CGPreflightListenEventAccess()
        let mic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        if accessibilityGranted != ax { accessibilityGranted = ax }
        if inputGranted != input { inputGranted = input }
        if microphoneGranted != mic { microphoneGranted = mic }
        if !ax { DictationKeys.shared.stop() }
        DictationKeys.shared.start()
        if input { AppControls.shared.retryTap?() }
    }
    func updatePanel() { panel?.updateVisibility(enabled && !UserDefaults.standard.bool(forKey: "hideDictationBar")) }
    func fnDown() {
        guard enabled, !AppControls.shared.paused, !busy else { return }
        holding = true; holdDelay?.cancel()
        holdDelay = Task {
            try? await Task.sleep(nanoseconds: 180_000_000)
            if !Task.isCancelled, holding, !handsFree { begin() }
        }
    }
    func fnUp() {
        holding = false; holdDelay?.cancel()
        if !handsFree, phase == .recording { finish() }
        else if !handsFree, phase == .preparing { cancel() }
    }
    func toggle() {
        guard enabled, !AppControls.shared.paused else { return }
        holdDelay?.cancel(); holding = false
        if phase == .recording {
            if handsFree { finish() } else { handsFree = true }
        } else if !busy { handsFree = true; begin() }
    }
    private func begin() {
        guard !busy else { return }
        guard SpeechModels.shared.ready else { holding = false; handsFree = false; showSettings?(); return }
        if IsSecureEventInputEnabled() { fail("Secure Input is active / Защищённый ввод активен"); return }
        panel?.dismissResult()
        target = InsertionTarget.capture(); targetBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        original = ""; result = ""; detectedLanguage = ""; phase = .preparing; message = ""
        let id = UUID(); generation = id; unloadTask?.cancel()
        work = Task {
            let allowed = await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: .audio) { continuation.resume(returning: $0) }
            }
            guard generation == id, !Task.isCancelled else { return }
            guard allowed else { fail("Enable Microphone in System Settings → Privacy & Security / Разрешите Microphone"); return }
            do {
                try microphone.start(); began = Date(); seconds = 0; phase = .recording
                timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
                    Task { @MainActor in self?.tick() }
                }
            } catch { fail(error.localizedDescription) }
        }
    }
    private func tick() {
        level = min(1, microphone.level * 12)
        seconds = Int(Date().timeIntervalSince(began))
        if seconds >= 120 || microphone.count >= 16000 * 120 { finish() }
    }
    func finish() {
        guard phase == .recording else { return }
        timer?.invalidate(); timer = nil; holding = false; handsFree = false
        let samples = microphone.stop(); level = 0
        // Silence is not sent to a generative recognizer.
        guard AudioGate.hasSpeech(samples) else { phase = .idle; return }
        phase = .transcribing
        let id = generation
        let language = UserDefaults.standard.string(forKey: "speechLanguage") ?? "auto"
        let cleanup = !UserDefaults.standard.bool(forKey: "disableTextCorrection")
        let vocabulary = UserDefaults.standard.string(forKey: "dictationVocabulary") ?? ""
        work = Task {
            do {
                let (text, language) = try await engine.transcribe(samples, language: language == "auto" ? nil : language)
                guard generation == id, !Task.isCancelled else { return }
                guard !text.isEmpty else { phase = .idle; return }
                original = text; detectedLanguage = language.uppercased(); var final = text
                if cleanup {
                    phase = .correcting
                    let editor = LocalEditor(); self.editor = editor
                    final = try await editor.correct(text, vocabulary: vocabulary)
                    self.editor = nil
                }
                guard generation == id, !Task.isCancelled else { return }
                if TextSafety.useChat(mode: UserDefaults.standard.string(forKey: "chatMode") ?? "auto", bundleID: targetBundleID) { final = TextSafety.chat(final) }
                result = final; lastTranscript = final
                if target?.insert(final) == true { phase = .idle } else { phase = .result; panel?.showResult() }
                unloadTask = Task {
                    try? await Task.sleep(nanoseconds: 120_000_000_000)
                    if !Task.isCancelled { await engine.unload() }
                }
            } catch is CancellationError { } catch {
                guard generation == id, !Task.isCancelled else { return }
                message = error.localizedDescription
                if !original.isEmpty { result = original; lastTranscript = original; phase = .result; panel?.showResult() }
                else { fail(error.localizedDescription) }
            }
        }
    }
    func cancel() {
        generation = UUID(); work?.cancel(); holdDelay?.cancel(); editor?.cancel(); editor = nil
        timer?.invalidate(); timer = nil; _ = microphone.stop(); level = 0; holding = false; handsFree = false
        phase = .idle; result = ""; original = ""; message = ""; panel?.dismissResult()
    }
    func pasteLast() {
        guard !busy, !lastTranscript.isEmpty else { return }
        if InsertionTarget.capture()?.insert(lastTranscript) != true { result = lastTranscript; phase = .result; panel?.showResult() }
    }
    func copy() {
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(result, forType: .string); phase = .idle; panel?.dismissResult()
    }
    private func fail(_ text: String) { message = text; phase = .failed; holding = false; handsFree = false; panel?.showResult() }
}

struct FnGesture {
    enum Action: Equatable { case down, up, toggle, cancel, paste }
    var fn = false
    var space = false
    mutating func handle(_ type: CGEventType, code: Int64, flags: CGEventFlags, busy: Bool, enabled: Bool, repeatKey: Bool = false) -> (Action?, Bool) {
        if type == .flagsChanged {
            guard code == 63 else {
                return (fn && !flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]).isEmpty ? .cancel : nil, false)
            }
            let next = flags.contains(.maskSecondaryFn)
            guard next != fn else { return (nil, false) }; fn = next
            let others = flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])
            return (enabled ? (next && others.isEmpty ? .down : .up) : nil, false)
        }
        if type == .keyUp, code == 49 { let consumed = space; space = false; return (nil, consumed) }
        guard type == .keyDown else { return (nil, false) }
        if fn && code == 49 && enabled { space = true; return (repeatKey ? nil : .toggle, true) }
        if code == 53 && busy { return (repeatKey ? nil : .cancel, true) }
        if code == 9 && enabled, flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]) == [.maskCommand, .maskControl] {
            return (repeatKey ? nil : .paste, true)
        }
        if fn && !space { return (.cancel, false) }
        return (nil, false)
    }
}

@MainActor final class DictationKeys {
    static let shared = DictationKeys()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    var gesture = FnGesture()
    func stop() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        CFMachPortInvalidate(tap); self.tap = nil; source = nil; gesture = FnGesture()
        DictationController.shared.keysAvailable = false; DictationController.shared.cancel()
    }
    func start() {
        guard tap == nil, AXIsProcessTrusted() else { return }
        let types: [CGEventType] = [.flagsChanged, .keyDown, .keyUp]
        let mask = types.reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, _ in
            MainActor.assumeIsolated {
                let keys = DictationKeys.shared; let controller = DictationController.shared
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    keys.gesture = FnGesture(); controller.cancel()
                    if let tap = keys.tap { CGEvent.tapEnable(tap: tap, enable: true) }; return Unmanaged.passUnretained(event)
                }
                let (action, suppress) = keys.gesture.handle(type, code: event.getIntegerValueField(.keyboardEventKeycode), flags: event.flags,
                    busy: controller.busy, enabled: controller.enabled && !AppControls.shared.paused, repeatKey: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
                switch action {
                case .down: controller.fnDown()
                case .up: controller.fnUp()
                case .toggle: controller.toggle()
                case .cancel: controller.cancel()
                case .paste: controller.pasteLast()
                case nil: break
                }
                return suppress ? nil : Unmanaged.passUnretained(event)
            }
        }, userInfo: nil)
        if let tap {
            DictationController.shared.keysAvailable = true
            source = CFMachPortCreateRunLoopSource(nil, tap, 0)
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes); CGEvent.tapEnable(tap: tap, enable: true)
        }
    }
}
