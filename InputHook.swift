import Cocoa
import ApplicationServices

struct KeyInput {
    let type: CGEventType
    let code: Int64
    let flags: CGEventFlags
    var repeated = false
    var own = false
    var captured: UInt64 = DispatchTime.now().uptimeNanoseconds
    static func capture(_ type: CGEventType, _ event: CGEvent) -> KeyInput {
        KeyInput(type: type, code: event.getIntegerValueField(.keyboardEventKeycode), flags: event.flags,
                 repeated: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
                 own: event.getIntegerValueField(.eventSourceUnixProcessID) == Int64(getpid()))
    }
}

struct HookSnapshot {
    var heartbeat: UInt64 = 0
    var enabled = false
    var busy = false
    var paused = false
    var recordingShortcut = false
    var layout = false
    var shortcut = LayoutShortcut(code: 49, flags: [.maskControl, .maskAlternate])
}
struct HookDecision {
    var action: FnGesture.Action?
    var suppress = false
    var layout = false
    var fault = false
    var language: String?
    var interaction = false
}

// Pure, bounded routing only. In particular: no AX, AppKit, pasteboard,
// preferences, IPC or synchronous dispatch to the main thread in a tap callback.
struct HookRouter {
    static let freshness: UInt64 = 150_000_000
    private var gesture = FnGesture()
    private var stale = false
    private var manualHeld: Int64?
    private(set) var faulted = false
    mutating func passThrough() { gesture = FnGesture(); manualHeld = nil }
    mutating func route(_ input: KeyInput, snapshot: HookSnapshot, now: UInt64) -> HookDecision {
        guard !faulted else { return HookDecision() }
        if input.type == .tapDisabledByTimeout || input.type == .tapDisabledByUserInput {
            faulted = true; passThrough()
            return HookDecision(action: .cancel, fault: true)
        }
        guard now >= snapshot.heartbeat, now - snapshot.heartbeat <= Self.freshness else {
            passThrough()
            defer { stale = true }
            return HookDecision(action: stale ? nil : .cancel)
        }
        stale = false
        guard !input.own else { return HookDecision() }
        guard !snapshot.paused, !snapshot.recordingShortcut else { passThrough(); return HookDecision() }
        // Mouse events must always pass through, even if routing is called by a test.
        guard [.keyDown, .keyUp, .flagsChanged].contains(input.type) else { return HookDecision() }
        if input.code == 53, input.flags.contains(.maskCommand), input.flags.contains(.maskAlternate) {
            passThrough(); return HookDecision() // macOS Force Quit always wins.
        }
        if input.type == .keyUp, input.code == manualHeld {
            manualHeld = nil; return HookDecision(suppress: true)
        }
        if input.type == .keyDown, snapshot.shortcut.matches(code: input.code, flags: input.flags) {
            manualHeld = input.code
            return HookDecision(suppress: true, layout: !input.repeated)
        }
        let (action, suppress) = gesture.handle(input.type, code: input.code, flags: input.flags,
                                               busy: snapshot.busy, enabled: snapshot.enabled, repeatKey: input.repeated)
        return HookDecision(action: action, suppress: suppress,
                            layout: input.type == .keyDown || (snapshot.layout && input.type == .keyUp))
    }
}

struct HookDeliveryBudget {
    static let limit = 32
    private(set) var pending = 0
    mutating func reserve() -> Bool {
        guard pending < Self.limit else { return false }
        pending += 1; return true
    }
    mutating func complete() { pending = max(0, pending - 1) }
}

final class InputHook: @unchecked Sendable {
    private let lock = NSLock()
    private var snapshot = HookSnapshot()
    private var loop: CFRunLoop?
    private var stopped = false
    private var budget = HookDeliveryBudget()
    private let ready: (Bool) -> Void
    private let deliver: (KeyInput, HookDecision) -> Void
    // Routing state below is owned exclusively by the dedicated run loop.
    enum Mode { case keyboard, observer }
    private let mode: Mode
    private var observerState = TapState()
    private var observerStopped = false
    private var router = HookRouter()
    private var tap: CFMachPort?
    init(mode: Mode = .keyboard, ready: @escaping (Bool) -> Void, deliver: @escaping (KeyInput, HookDecision) -> Void) {
        self.mode = mode; self.ready = ready; self.deliver = deliver
    }
    func update(_ value: HookSnapshot) { lock.lock(); snapshot = value; lock.unlock() }
    private func current() -> HookSnapshot? {
        // The system's input-delivery thread must never wait for ANY lock owner.
        guard lock.try() else { return nil }
        defer { lock.unlock() }; return snapshot
    }
    func start() {
        let thread = Thread { [self] in autoreleasepool { run() } }
        thread.name = mode == .keyboard ? "CMD En-Ru input routing" : "CMD En-Ru passive monitoring"; thread.qualityOfService = .userInteractive; thread.start()
    }
    func stop() {
        lock.lock(); stopped = true; let runLoop = loop; lock.unlock()
        if let runLoop {
            CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { CFRunLoopStop(runLoop) }
            CFRunLoopWakeUp(runLoop)
        }
    }
    private func run() {
        let runLoop = CFRunLoopGetCurrent()!
        lock.lock(); loop = runLoop; let shouldStop = stopped; lock.unlock()
        guard !shouldStop else { return }
        let types: [CGEventType] = mode == .keyboard ? [.flagsChanged, .keyDown, .keyUp] : [.flagsChanged, .keyDown, .keyUp, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel, .leftMouseDragged]
        let mask = types.reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: mode == .keyboard ? .defaultTap : .listenOnly,
            eventsOfInterest: mask, callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let owner = Unmanaged<InputHook>.fromOpaque(context).takeUnretainedValue()
                return owner.receive(type, event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else {
            lock.lock(); loop = nil; lock.unlock()
            DispatchQueue.main.async { [ready] in ready(false) }; return
        }
        // Newly created taps are enabled by Quartz. Disable until a servicing
        // run loop exists; every failure/stop path invalidates the Mach port.
        CGEvent.tapEnable(tap: tap, enable: false)
        defer {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap); self.tap = nil
            lock.lock(); loop = nil; lock.unlock()
        }
        guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else {
            DispatchQueue.main.async { [ready] in ready(false) }; return
        }
        CFRunLoopAddSource(runLoop, source, .commonModes)
        defer { CFRunLoopRemoveSource(runLoop, source, .commonModes) }
        lock.lock(); let aborted = stopped; lock.unlock()
        guard !aborted else { return }
        CGEvent.tapEnable(tap: tap, enable: true)
        DispatchQueue.main.async { [ready] in ready(true) }
        CFRunLoopRun()
    }
    private func enqueue(_ input: KeyInput, _ decision: HookDecision) -> Bool {
        guard lock.try() else { return false }
        let reserved = budget.reserve(); lock.unlock()
        guard reserved else { return false }
        DispatchQueue.main.async { [self] in
            defer { lock.lock(); budget.complete(); lock.unlock() }
            deliver(input, decision)
        }
        return true
    }
    private func receive(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let input = KeyInput.capture(type, event)
        if mode == .observer {
            guard !observerStopped else { return Unmanaged.passUnretained(event) }
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                observerStopped = true; observerState.reset()
                if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
                return Unmanaged.passUnretained(event)
            }
            let language = observerState.handle(type, code: CGKeyCode(input.code), flags: input.flags, time: event.timestamp)
            _ = enqueue(input, HookDecision(language: language, interaction: true))
            return Unmanaged.passUnretained(event)
        }
        let decision = router.route(input, snapshot: current() ?? HookSnapshot(), now: input.captured)
        if decision.fault {
            // Fail open. Never re-enable a hook the system disabled as unresponsive.
            if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
            DispatchQueue.main.async { [deliver] in deliver(input, decision) }
            return Unmanaged.passUnretained(event)
        }
        if decision.action != nil || decision.layout {
            guard enqueue(input, decision) else { router.passThrough(); return Unmanaged.passUnretained(event) }
        }
        return decision.suppress ? nil : Unmanaged.passUnretained(event)
    }
}
