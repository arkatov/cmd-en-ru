import Cocoa
import AVFoundation
import Combine
import ApplicationServices
import Carbon

@MainActor final class UILanguage: ObservableObject {
    static let shared = UILanguage()
    @Published var russian = UserDefaults.standard.string(forKey: "interfaceLanguage") == "ru"
    func text(_ en: String, _ ru: String) -> String { russian ? ru : en }
}

// Callback runs on the audio thread. Shared audio storage is bounded and locked;
// no UI or inference work is performed in the tap.
final class MicrophoneCapture: @unchecked Sendable {
    private var engine = AVAudioEngine()
    private let lock = NSLock()
    private var samples: [Float] = []
    private var amplitude: Float = 0
    private var running = false
    var level: Float { lock.lock(); defer { lock.unlock() }; return amplitude }
    var count: Int { lock.lock(); defer { lock.unlock() }; return samples.count }
    func owns(_ object: Any?) -> Bool { (object as? AVAudioEngine) === engine }
    var engineRunning: Bool { engine.isRunning }
    func start() throws {
        engine = AVAudioEngine()
        let input = engine.inputNode
        guard let unit = input.audioUnit else { throw DictationError.message("Microphone unavailable / Микрофон недоступен") }
        try InputDevices.apply(to: unit, uid: UserDefaults.standard.string(forKey: "dictationMicrophone") ?? "system")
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


enum AudioConfiguration {
    static func interrupted(recording: Bool, ownEngine: Bool, running: Bool) -> Bool {
        recording && ownEngine && !running
    }
}

enum DictationPhase: Equatable { case idle, preparing, recording, transcribing, correcting, result, failed }

@MainActor final class DictationController: ObservableObject {
    static let shared = DictationController()
    @Published var accessibilityGranted = false
    @Published var inputGranted = false
    @Published var inputHookFault = false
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
    private var engine = SpeechEngine()
    private var recognitionTimeout: Task<Void, Never>?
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
            MainActor.assumeIsolated { self.refreshPermissions(); self.updatePanel() }
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { ClipboardPaste.restorePending(); self.cancel() }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in self.cancel() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { note in
            Task { @MainActor in
                let own = self.microphone.owns(note.object)
                let running = self.microphone.engineRunning
                NSLog("Dictation diagnostic: audio configuration changed, capture=\(own), running=\(running), phase=\(self.phase)")
                if AudioConfiguration.interrupted(recording: self.phase == .recording, ownEngine: own, running: running) {
                    self.timer?.invalidate(); self.timer = nil; _ = self.microphone.stop()
                    self.fail("Microphone configuration changed. Try recording again. / Конфигурация микрофона изменилась. Повторите запись.")
                }
            }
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
        if input { AppControls.shared.retryTap?() } else { stopEventTap() }
    }
    func updatePanel() { panel?.updateVisibility(enabled && !UserDefaults.standard.bool(forKey: "hideDictationBar")) }
    func fnDown() {
        NSLog("Dictation diagnostic: Fn down, enabled=\(enabled), paused=\(AppControls.shared.paused), phase=\(phase)")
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
        NSLog("Dictation diagnostic: toggle, enabled=\(enabled), paused=\(AppControls.shared.paused), phase=\(phase)")
        guard enabled, !AppControls.shared.paused else { return }
        holdDelay?.cancel(); holding = false
        if phase == .recording {
            if handsFree { finish() } else { handsFree = true }
        } else if !busy { handsFree = true; begin() }
    }
    private func begin() {
        NSLog("Dictation diagnostic: begin, modelsReady=\(SpeechModels.shared.ready), phase=\(phase)")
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
            NSLog("Dictation diagnostic: microphone permission=\(allowed)")
            guard allowed else { fail("Enable Microphone in System Settings → Privacy & Security / Разрешите Microphone"); return }
            do {
                try microphone.start(); began = Date(); seconds = 0; phase = .recording
                NSLog("Dictation diagnostic: recording started")
                let recordingEngine = engine
                Task { try? await recordingEngine.prepare() }
                scheduleUnload()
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
        let omitPeriod = UserDefaults.standard.bool(forKey: "omitSingleSentencePeriod")
        let lowercaseShort = UserDefaults.standard.bool(forKey: "lowercaseShortDictation")
        let vocabulary = UserDefaults.standard.string(forKey: "dictationVocabulary") ?? ""
        let recognitionEngine = engine
        // Allow extra time for long recordings, including cold model loading.
        let timeout = max(45, samples.count / 16_000 + 30)
        recognitionTimeout = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(timeout) * 1_000_000_000) }
            catch { return }
            guard let self, self.generation == id, self.phase == .transcribing else { return }
            self.cancel(reason: "recognition timeout")
            let l = UILanguage.shared
            self.fail(l.text("Recognition timed out. Try dictating again.", "Распознавание не завершилось вовремя. Попробуйте ещё раз."))
        }
        work = Task {
            defer {
                if generation == id {
                    recognitionTimeout?.cancel()
                    recognitionTimeout = nil
                }
            }
            do {
                let (text, language) = try await recognitionEngine.transcribe(samples, language: language == "auto" ? nil : language)
                guard generation == id, !Task.isCancelled else { return }
                recognitionTimeout?.cancel()
                guard !text.isEmpty else { phase = .idle; return }
                original = text; detectedLanguage = language.uppercased(); var final = text
                if cleanup {
                    phase = .correcting
                    let editor = LocalEditor(); self.editor = editor
                    final = try await editor.correct(text, vocabulary: vocabulary)
                    self.editor = nil
                }
                guard generation == id, !Task.isCancelled else { return }
                final = TextSafety.dictationText(final, omitSingleSentencePeriod: omitPeriod, lowercaseShortPhrases: lowercaseShort, vocabulary: vocabulary)
                if TextSafety.useChat(mode: UserDefaults.standard.string(forKey: "chatMode") ?? "auto", bundleID: targetBundleID) { final = TextSafety.chat(final) }
                result = final; lastTranscript = final
                if target?.insert(final) == true { phase = .idle } else { phase = .result; panel?.showResult() }
                scheduleUnload()
            } catch is CancellationError {
                guard generation == id, !Task.isCancelled else { return }
                cancel(reason: "recognition interrupted")
                let l = UILanguage.shared
                fail(l.text("Dictation was interrupted. Try again.", "Диктовка прервалась. Попробуйте ещё раз."))
            } catch {
                guard generation == id, !Task.isCancelled else { return }
                message = error.localizedDescription
                if !original.isEmpty { result = TextSafety.dictationText(original, omitSingleSentencePeriod: omitPeriod, lowercaseShortPhrases: lowercaseShort, vocabulary: vocabulary); lastTranscript = result; phase = .result; panel?.showResult() }
                else { fail(error.localizedDescription) }
            }
        }
    }
    private func scheduleUnload() {
        unloadTask?.cancel()
        unloadTask = Task {
            try? await Task.sleep(nanoseconds: 120_000_000_000)
            if !Task.isCancelled {
                if busy { scheduleUnload() } else { await engine.unload() }
            }
        }
    }
    func cancel(reason: String = "request") {
        if busy { NSLog("Dictation diagnostic: cancel, reason=\(reason), phase=\(phase)") }
        if phase == .transcribing { engine = SpeechEngine() }
        recognitionTimeout?.cancel()
        recognitionTimeout = nil
        generation = UUID(); work?.cancel(); holdDelay?.cancel(); editor?.cancel(); editor = nil
        timer?.invalidate(); timer = nil; _ = microphone.stop(); level = 0; holding = false; handsFree = false
        phase = .idle; result = ""; original = ""; message = ""; panel?.dismissResult()
        scheduleUnload()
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
        if code == 53 && busy && flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]).isEmpty { return (repeatKey ? nil : .cancel, true) }
        if code == 9 && enabled, flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]) == [.maskCommand, .maskControl] {
            return (repeatKey ? nil : .paste, true)
        }
        if fn && !space { return (.cancel, false) }
        return (nil, false)
    }
}

@MainActor final class DictationKeys {
    static let shared = DictationKeys()
    private var hook: InputHook?
    private var heartbeat: Timer?
    private var generation = UUID()
    func stop() {
        guard hook != nil else { return }
        generation = UUID(); hook?.stop(); hook = nil
        heartbeat?.invalidate(); heartbeat = nil
        DictationController.shared.keysAvailable = false; DictationController.shared.cancel(reason: "keyboard permission lost")
    }
    func refreshSnapshot() {
        let controller = DictationController.shared
        hook?.update(HookSnapshot(heartbeat: DispatchTime.now().uptimeNanoseconds,
            enabled: controller.enabled, busy: controller.busy, paused: AppControls.shared.paused || controller.inputHookFault,
            recordingShortcut: ShortcutRecorder.shared.recording,
            layout: UserDefaults.standard.bool(forKey: "layoutCorrection"), shortcut: LayoutShortcut.current))
    }
    func start() {
        guard hook == nil, DictationController.shared.accessibilityGranted, DictationController.shared.inputGranted else { return }
        let id = UUID(); generation = id
        DictationController.shared.inputHookFault = false
        let driver = InputHook(ready: { [weak self] available in
            MainActor.assumeIsolated {
                guard let self, self.generation == id else { return }
                DictationController.shared.keysAvailable = available
                DictationController.shared.inputHookFault = !available
            }
        }, deliver: { [weak self] input, decision in
            MainActor.assumeIsolated {
                guard let self, self.generation == id else { return }
                let controller = DictationController.shared
                if decision.fault {
                    controller.keysAvailable = false; controller.inputHookFault = true
                    controller.cancel(reason: "input hook fault"); return
                }
                let now = DispatchTime.now().uptimeNanoseconds
                let fresh = now >= input.captured && now - input.captured <= HookRouter.freshness
                guard fresh || decision.action == .up || decision.action == .cancel else { return }
                if decision.layout { _ = LayoutCorrection.handle(input) }
                switch decision.action {
                case .down: controller.fnDown()
                case .up: controller.fnUp()
                case .toggle: controller.toggle()
                case .cancel: controller.cancel(reason: "keyboard action")
                case .paste: controller.pasteLast()
                case nil: break
                }
            }
        })
        hook = driver; refreshSnapshot(); driver.start()
        heartbeat = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshSnapshot() }
        }
        if let heartbeat { RunLoop.main.add(heartbeat, forMode: .common) }
    }
}
