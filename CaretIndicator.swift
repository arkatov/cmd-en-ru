import Cocoa
import Carbon
import ApplicationServices

// Only selection geometry is queried; field values and typed text are never read.
final class CaretIndicator {
    private let panel: NSPanel
    private let dot = NSImageView(frame: NSRect(x: 1, y: 1, width: 14, height: 14))
    private let blue = NSImage(named: "DotBlue")
    private let red = NSImage(named: "DotRed")
    private let worker = DispatchQueue(label: "local.cmdlayout.caret", qos: .userInteractive)
    private var timer: Timer?
    private var observer: AXObserver?
    private var observerPID: pid_t = 0
    private var observed: [AXUIElement] = []
    private var busy = false
    private var pending = false
    private var delayed = false
    private var lastActivity = Date.distantPast
    private var lastPoll = Date.distantPast
    private var lastStatus = ""
    private struct Anchor {
        var pid: pid_t
        var id: CGWindowID
        var element: AXUIElement
        var bounds: CGRect
        var localCaret: CGRect
    }
    private var anchor: Anchor?
    private var lastMotion = Date.distantPast
    private let notifications = [kAXFocusedUIElementChangedNotification, kAXFocusedWindowChangedNotification,
                                 kAXSelectedTextChangedNotification, kAXValueChangedNotification,
                                 kAXMovedNotification, kAXResizedNotification]
    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 16, height: 16),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.ignoresMouseEvents = true; panel.hidesOnDeactivate = false; panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        dot.imageScaling = .scaleProportionallyUpOrDown
        panel.contentView?.addSubview(dot)
    }
    private func status(_ message: String) {
        guard CommandLine.arguments.contains("--diagnostics"), message != lastStatus else { return }
        lastStatus = message
        try? message.write(toFile: NSTemporaryDirectory() + "cmd-en-ru-status.txt", atomically: true, encoding: .utf8)
    }
    private func hide(_ reason: String) { panel.orderOut(nil); anchor = nil; status(reason) }
    func start() {
        if !AXIsProcessTrusted() {
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                           object: nil, queue: .main) { [weak self] _ in self?.interaction() }
        // A short active fallback covers editors that omit AX notifications. Idle queries are reduced.
        timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let now = Date()
            let active = now.timeIntervalSince(self.lastActivity) < 0.5 || NSEvent.pressedMouseButtons & 1 != 0
            if active || now.timeIntervalSince(self.lastPoll) >= 0.15 { self.lastPoll = now; self.requestUpdate() }
        }
        timer?.tolerance = 0.002
        RunLoop.main.add(timer!, forMode: .common)
    }
    // Called after keyboard, scrolling and window-drag events. Query again after the editor's layout pass.
    func interaction() {
        lastActivity = Date(); requestUpdate()
        guard !delayed else { return }; delayed = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self] in
            self?.delayed = false; self?.requestUpdate()
        }
    }
    private func attach(_ pid: pid_t) {
        guard observerPID != pid else { return }
        if let observer = observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        observer = nil; observed.removeAll(); observerPID = pid
        let callback: AXObserverCallback = { _, _, _, context in
            guard let context = context else { return }
            let owner = Unmanaged<CaretIndicator>.fromOpaque(context).takeUnretainedValue()
            owner.interaction()
        }
        var created: AXObserver?
        guard AXObserverCreate(pid, callback, &created) == .success, let created = created else { return }
        observer = created
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
    }
    private func watch(_ elements: [AXUIElement]) {
        guard let observer = observer else { return }
        // Refresh only when the focused field/window changes; registrations are kept bounded.
        if elements.count == observed.count && zip(elements, observed).allSatisfy({ CFEqual($0.0, $0.1) }) { return }
        for element in observed { for name in notifications { AXObserverRemoveNotification(observer, element, name as CFString) } }
        observed = elements
        for element in elements {
            for name in notifications { AXObserverAddNotification(observer, element, name as CFString, Unmanaged.passUnretained(self).toOpaque()) }
        }
    }
    private struct Geometry {
        var rect: CGRect?
        var elements: [AXUIElement] = []
        var reason = "Caret bounds unavailable"
        var window: AXUIElement?
        var windowBounds: CGRect?
    }
    private static func geometry(_ pid: pid_t) -> Geometry {
        let app = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(app, 0.025)
        var result = Geometry(); result.elements = [app]
        func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
        }
        if let window = attribute(app, kAXFocusedWindowAttribute), CFGetTypeID(window) == AXUIElementGetTypeID() {
            let element = window as! AXUIElement
            result.elements.append(element); result.window = element
            if let position = attribute(element, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
               let size = attribute(element, kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID() {
                var origin = CGPoint.zero; var dimensions = CGSize.zero
                if AXValueGetValue(position as! AXValue, .cgPoint, &origin), AXValueGetValue(size as! AXValue, .cgSize, &dimensions) {
                    result.windowBounds = CGRect(origin: origin, size: dimensions)
                }
            }
        }
        guard let focused = attribute(app, kAXFocusedUIElementAttribute), CFGetTypeID(focused) == AXUIElementGetTypeID() else { return result }
        let field = focused as! AXUIElement; result.elements.append(field)
        guard attribute(field, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole else { result.reason = "Secure field"; return result }
        guard let value = attribute(field, kAXSelectedTextRangeAttribute), CFGetTypeID(value) == AXValueGetTypeID() else { return result }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range), range.length == 0 else { result.reason = "Selection not a caret"; return result }
        var bounds: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(field, kAXBoundsForRangeParameterizedAttribute as CFString, value, &bounds) == .success,
              let bounds = bounds, CFGetTypeID(bounds) == AXValueGetTypeID() else { return result }
        var rect = CGRect.zero
        guard AXValueGetValue(bounds as! AXValue, .cgRect, &rect), rect.height > 0, rect.height < 200,
              rect.width < 20, rect.minX.isFinite, rect.minY.isFinite else { return result }
        result.rect = rect; return result
    }
    // WindowServer reports window movement independently of an editor's delayed AX layout.
    private static func windowInfo(_ id: CGWindowID? = nil) -> [[String: Any]] {
        let options: CGWindowListOption = id == nil ? [.optionOnScreenOnly, .excludeDesktopElements] : .optionIncludingWindow
        return CGWindowListCopyWindowInfo(options, id ?? kCGNullWindowID) as? [[String: Any]] ?? []
    }
    private static func bounds(_ info: [String: Any]) -> CGRect? {
        guard let dictionary = info[kCGWindowBounds as String] as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: dictionary)
    }
    private func followWindow(_ pid: pid_t) {
        guard var saved = anchor, saved.pid == pid,
              let info = Self.windowInfo(saved.id).first,
              (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
              let current = Self.bounds(info) else { return }
        guard abs(current.width - saved.bounds.width) < 1, abs(current.height - saved.bounds.height) < 1 else {
            hide("Window resized; awaiting layout"); return
        }
        if current.origin != saved.bounds.origin {
            lastMotion = Date()
            saved.bounds = current; anchor = saved
            show(saved.localCaret.offsetBy(dx: current.minX, dy: current.minY))
        }
    }
    private func accept(_ result: Geometry, pid: pid_t, caret: CGRect) {
        guard let window = result.window, let axBounds = result.windowBounds else {
            anchor = nil; show(caret); return
        }
        var info: [String: Any]?
        if let saved = anchor, saved.pid == pid, CFEqual(saved.element, window) {
            info = Self.windowInfo(saved.id).first
        } else {
            // Only enumerate at focus changes, not on every frame.
            info = Self.windowInfo().filter {
                ($0[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid &&
                ($0[kCGWindowLayer as String] as? NSNumber)?.intValue == 0
            }.min { a, b in
                func distance(_ row: [String: Any]) -> CGFloat {
                    guard let r = Self.bounds(row) else { return .greatestFiniteMagnitude }
                    return abs(r.minX - axBounds.minX) + abs(r.minY - axBounds.minY) + abs(r.width - axBounds.width) + abs(r.height - axBounds.height)
                }
                return distance(a) < distance(b)
            }
        }
        guard let info = info, let current = Self.bounds(info),
              let id = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value else { anchor = nil; show(caret); return }
        guard abs(current.width - axBounds.width) < 1, abs(current.height - axBounds.height) < 1 else {
            hide("Window resized; awaiting layout"); return
        }
        // During a drag, reject stale AX replies instead of letting them pull the dot backwards.
        if let saved = anchor, saved.id == id,
           (NSEvent.pressedMouseButtons & 1 != 0 || Date().timeIntervalSince(lastMotion) < 0.12) {
            show(saved.localCaret.offsetBy(dx: current.minX, dy: current.minY)); return
        }
        let local = caret.offsetBy(dx: -axBounds.minX, dy: -axBounds.minY)
        anchor = Anchor(pid: pid, id: id, element: window, bounds: current, localCaret: local)
        show(local.offsetBy(dx: current.minX, dy: current.minY))
    }
    private func requestUpdate() {
        guard !AppControls.shared.paused, AppControls.shared.indicatorEnabled else { hide("Indicator disabled"); return }
        guard AXIsProcessTrusted() else { hide("Accessibility permission missing"); return }
        guard !IsSecureEventInputEnabled(), let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != getpid() else { hide("Secure input or no external app"); return }
        followWindow(front.processIdentifier)
        if busy { pending = true; return }
        let pid = front.processIdentifier; attach(pid); busy = true
        worker.async { [weak self] in
            let result = Self.geometry(pid)
            DispatchQueue.main.async {
                guard let self = self else { return }; self.busy = false
                if NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
                    self.watch(result.elements)
                    if !AppControls.shared.paused, AppControls.shared.indicatorEnabled, !IsSecureEventInputEnabled(), let rect = result.rect { self.accept(result, pid: pid, caret: rect) }
                    else if NSEvent.pressedMouseButtons & 1 != 0, let saved = self.anchor, saved.pid == pid,
                            !AppControls.shared.paused, AppControls.shared.indicatorEnabled, !IsSecureEventInputEnabled(),
                            result.reason != "Secure field", result.reason != "Selection not a caret" {
                        self.followWindow(pid)
                    } else { self.hide(result.reason) }
                } else { self.hide("Focus changed") }
                if self.pending { self.pending = false; self.requestUpdate() }
            }
        }
    }
    private func show(_ rect: CGRect) {
        let langs = languages(TISCopyCurrentKeyboardInputSource().takeRetainedValue())
        if langs.contains("ru") { dot.image = red }
        else if langs.contains("en") { dot.image = blue }
        else { hide("Language unsupported"); return }
        guard let main = NSScreen.screens.first else { return }
        let size = AppControls.shared.dotSize
        let side = size + 2
        dot.frame = NSRect(x: 1, y: 1, width: size, height: size)
        var origin = CGPoint(x: rect.midX - side / 2, y: main.frame.maxY - rect.minY + AppControls.shared.offset)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: rect.midX, y: main.frame.maxY - rect.midY)) }), origin.y + side > screen.visibleFrame.maxY {
            origin.y = main.frame.maxY - rect.maxY - side - 3
        }
        let frame = CGRect(origin: origin, size: CGSize(width: side, height: side))
        guard NSScreen.screens.contains(where: { $0.frame.contains(frame) }) else { hide("Caret outside display"); return }
        panel.setFrame(frame, display: true, animate: false)
        if !panel.isVisible { panel.orderFrontRegardless() }
        status("Indicator visible")
    }
}
