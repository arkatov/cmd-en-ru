import Cocoa

func runInputHookTests() {
    func check(_ condition: @autoclosure () -> Bool, _ label: String) {
        if !condition() { FileHandle.standardError.write(Data(("Input safety test failed: " + label + "\n").utf8)); exit(1) }
    }
    let now: UInt64 = 1_000_000_000
    var snapshot = HookSnapshot(heartbeat: now, enabled: true, busy: true, layout: true)
    var router = HookRouter()
    let fn = KeyInput(type: .flagsChanged, code: 63, flags: .maskSecondaryFn)
    check(router.route(fn, snapshot: snapshot, now: now).action == .down, "Fresh Fn routes normally")
    let space = KeyInput(type: .keyDown, code: 49, flags: .maskSecondaryFn)
    check(router.route(space, snapshot: snapshot, now: now).suppress, "Fresh Fn Space consumed")
    let frozen = now + HookRouter.freshness + 1
    check(!router.route(space, snapshot: snapshot, now: frozen).suppress, "Stalled main thread cannot block input")
    for _ in 0..<10000 {
        check(!router.route(KeyInput(type: .leftMouseDown, code: 49, flags: [.maskControl,.maskAlternate]), snapshot: snapshot, now: frozen).suppress, "Mouse clicks pass during stalls")
        check(!router.route(space, snapshot: snapshot, now: frozen).suppress, "No intercept while heartbeat is stale")
    }
    var startupRouter = HookRouter()
    _ = startupRouter.route(fn, snapshot: snapshot, now: now)
    let delayedKey = startupRouter.route(KeyInput(type: .keyDown, code: 0, flags: []), snapshot: snapshot, now: frozen)
    check(delayedKey.action == nil && !delayedKey.suppress, "Microphone startup delay cannot cancel recording")
    let delayedRelease = startupRouter.route(KeyInput(type: .flagsChanged, code: 63, flags: []), snapshot: snapshot, now: frozen)
    check(delayedRelease.action == .up && !delayedRelease.suppress, "Delayed Fn release ends hold-to-talk without swallowing input")
    snapshot.heartbeat = frozen
    check(router.route(KeyInput(type: .tapDisabledByTimeout, code: 0, flags: []), snapshot: snapshot, now: frozen).fault, "Timeout is a latched safety fault")
    check(!router.route(space, snapshot: snapshot, now: frozen).suppress, "Timed out hook never auto-rearms")
    var fresh = HookRouter()
    check(!fresh.route(KeyInput(type: .leftMouseDown, code: 49, flags: [.maskControl,.maskAlternate]), snapshot: snapshot, now: frozen).suppress, "Mouse clicks never intercepted, even with matching shortcut bits")
    snapshot.paused = true
    check(!fresh.route(space, snapshot: snapshot, now: frozen).suppress, "Pause passes input")
    snapshot.paused = false; snapshot.recordingShortcut = true
    check(!fresh.route(space, snapshot: snapshot, now: frozen).suppress, "Shortcut assignment passes global keys")
    snapshot.recordingShortcut = false
    snapshot.shortcut = LayoutShortcut(code: 53, flags: [.maskCommand,.maskAlternate])
    let emergency = fresh.route(KeyInput(type: .keyDown, code: 53, flags: [.maskCommand,.maskAlternate]), snapshot: snapshot, now: frozen)
    check(!emergency.suppress && emergency.action == nil, "Force Quit always bypasses even a malformed custom shortcut")
    snapshot.shortcut = LayoutShortcut(code: 49, flags: [.maskControl,.maskAlternate])
    var customRouter = HookRouter()
    snapshot.shortcut = LayoutShortcut(code: 49, flags: [.maskCommand,.maskShift])
    let custom = customRouter.route(KeyInput(type: .keyDown, code: 49, flags: [.maskCommand,.maskShift]), snapshot: snapshot, now: frozen)
    check(custom.suppress && custom.layout, "User-assigned Shift Command Space routes conversion globally")
    snapshot.shortcut = LayoutShortcut(code: 49, flags: [.maskControl,.maskAlternate])
    var budget = HookDeliveryBudget()
    for _ in 0..<HookDeliveryBudget.limit { check(budget.reserve(), "Delivery slot available") }
    for _ in 0..<10000 { check(!budget.reserve(), "Stalled UI queue cannot grow without bound") }
    check(budget.pending == HookDeliveryBudget.limit, "Hard queue size bound")
    budget.complete(); check(budget.reserve(), "Delivery capacity recovers")
    snapshot.recordingShortcut = false
    var manual = HookRouter()
    let shortcut = KeyInput(type: .keyDown, code: 49, flags: [.maskControl,.maskAlternate])
    check(manual.route(shortcut, snapshot: snapshot, now: frozen).suppress, "Manual shortcut down consumed")
    check(manual.route(KeyInput(type: .keyUp, code: 49, flags: []), snapshot: snapshot, now: frozen).suppress, "Matching up consumed after modifiers release")
    check(!manual.route(KeyInput(type: .keyUp, code: 49, flags: [.maskControl,.maskAlternate]), snapshot: snapshot, now: frozen).suppress, "Unpaired key up always passes")
    // This CLI main thread deliberately waits while routing runs elsewhere.
    // No real global hook is installed and no real user input is intercepted.
    let complete = DispatchSemaphore(value: 0)
    DispatchQueue.global(qos: .userInitiated).async {
        var worker = HookRouter()
        let frozenUI = HookSnapshot(heartbeat: now, enabled: true, busy: true)
        for _ in 0..<50000 {
            if worker.route(space, snapshot: frozenUI, now: frozen).suppress { exit(1) }
        }
        complete.signal()
    }
    check(complete.wait(timeout: .now() + 1) == .success, "Routing never waits for the blocked main thread")
    print("Input-hook stall, mouse passthrough and fail-open tests passed")
}
