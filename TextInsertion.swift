import Cocoa
import ApplicationServices
import Carbon

// Selection is optional: WebKit's editable elements do not consistently expose
// AXSelectedTextRange. Field identity and window identity remain mandatory checks.
struct InsertionTarget {
    let pid: pid_t
    let bundleID: String
    let element: AXUIElement
    let window: AXUIElement?
    let range: CFTypeRef?

    static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        AXUIElementSetMessagingTimeout(element, 0.03)
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
    static func axElement(_ value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
    @MainActor static func capture() -> InsertionTarget? {
        guard !IsSecureEventInputEnabled(), DictationController.shared.accessibilityGranted, let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != getpid() else { return nil }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, 0.03)
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.03)
        // The system-wide broker can resolve WebKit's remote focused element.
        let candidates = [axElement(attribute(system, kAXFocusedUIElementAttribute)),
                          axElement(attribute(appElement, kAXFocusedUIElementAttribute))].compactMap { $0 }
        guard let element = candidates.first(where: allowed) else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.03)
        return InsertionTarget(pid: app.processIdentifier, bundleID: app.bundleIdentifier ?? "", element: element,
            window: axElement(attribute(appElement, kAXFocusedWindowAttribute)),
            range: attribute(element, kAXSelectedTextRangeAttribute))
    }
    static func allowed(_ element: AXUIElement) -> Bool {
        guard attribute(element, kAXSubroleAttribute) as? String != "AXSecureTextField",
              attribute(element, kAXEnabledAttribute) as? Bool != false else { return false }
        let role = attribute(element, kAXRoleAttribute) as? String ?? ""
        return editableRole(role, explicitlyEditable: attribute(element, "AXEditable") as? Bool == true)
    }
    static func editableRole(_ role: String, explicitlyEditable: Bool) -> Bool {
        ["AXTextField", "AXTextArea", "AXComboBox"].contains(role)
            || (explicitlyEditable && ["AXWebArea", "AXGroup"].contains(role))
    }
    static func filenameField(bundleID: String, identifier: String) -> Bool {
        bundleID == "com.apple.finder" || identifier == "saveAsNameTextField"
    }
    var isFilenameField: Bool {
        Self.filenameField(bundleID: bundleID, identifier: Self.attribute(element, kAXIdentifierAttribute) as? String ?? "")
    }
    static func sameSelection(_ a: CFTypeRef?, _ b: CFTypeRef?) -> Bool {
        switch (a,b) {
        case (nil,nil): return true
        case let (a?,b?): return CFEqual(a,b)
        default: return false
        }
    }
    @MainActor func stillFocused(compareSelection: Bool = true) -> Bool {
        guard let now = Self.capture(), now.pid == pid, CFEqual(element, now.element), (!compareSelection || Self.sameSelection(range, now.range)) else { return false }
        return Self.sameSelection(window, now.window)
    }
    @MainActor func insert(_ text: String) -> Bool {
        guard !text.isEmpty, stillFocused() else { return false }
        // Dictation uses the normal keyboard route in every editor, including
        // browser fields hosted outside the browser’s main process.
        if ClipboardPaste.insert(text, into: self, throughSession: true) { return true }
        guard stillFocused() else { return false }
        var settable: DarwinBoolean = false
        if AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &settable) == .success, settable.boolValue,
           AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, text as CFString) == .success { return true }
        for (index, part) in Self.unicodeChunks(text).enumerated() {
            guard stillFocused(compareSelection: index == 0), let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
                  let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) else { return false }
            down.keyboardSetUnicodeString(stringLength: part.count, unicodeString: part)
            up.keyboardSetUnicodeString(stringLength: part.count, unicodeString: part)
            down.flags = []; up.flags = []; down.postToPid(pid); up.postToPid(pid)
        }
        return true
    }
    static func unicodeChunks(_ text: String) -> [[UniChar]] {
        let units = Array(text.utf16); var index = 0; var parts: [[UniChar]] = []
        while index < units.count {
            var end = min(units.count, index + 180)
            if end < units.count && (0xD800...0xDBFF).contains(units[end - 1]) { end -= 1 }
            parts.append(Array(units[index..<end])); index = end
        }
        return parts
    }
}

struct PasteboardSnapshot {
    let items: [NSPasteboardItem]
    init?(_ board: NSPasteboard) {
        var copied: [NSPasteboardItem] = []; var bytes = 0
        for item in board.pasteboardItems ?? [] {
            let clone = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type) else { return nil }
                bytes += data.count
                guard bytes <= 16 * 1024 * 1024 else { return nil }
                clone.setData(data, forType: type)
            }
            copied.append(clone)
        }
        items = copied
    }
    func restore(_ board: NSPasteboard, ifChangeCount count: Int) {
        guard board.changeCount == count else { return }
        board.clearContents()
        if !items.isEmpty { board.writeObjects(items) }
    }
}

@MainActor enum ClipboardPaste {
    private static var pending: (PasteboardSnapshot, Int, DispatchWorkItem)?
    static func restorePending() {
        guard let (snapshot,count,job) = pending else { return }
        pending = nil; job.cancel(); snapshot.restore(.general, ifChangeCount: count)
    }
    static func insert(_ text: String, into target: InsertionTarget, expectedSelection: String? = nil, throughSession: Bool = false) -> Bool {
        restorePending()
        let board = NSPasteboard.general
        guard CGPreflightPostEventAccess(), let snapshot = PasteboardSnapshot(board), target.stillFocused(),
              let down = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: false) else { return false }
        let item = NSPasteboardItem(); item.setString(text, forType: .string)
        item.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        board.clearContents()
        guard board.writeObjects([item]) else { snapshot.restore(board, ifChangeCount: board.changeCount); return false }
        let count = board.changeCount
        guard target.stillFocused() else { snapshot.restore(board, ifChangeCount: count); return false }
        if let expectedSelection, InsertionTarget.attribute(target.element, kAXSelectedTextAttribute) as? String != expectedSelection {
            snapshot.restore(board, ifChangeCount: count); return false
        }
        down.flags = .maskCommand; up.flags = .maskCommand
        if throughSession {
            down.post(tap: .cgSessionEventTap)
            up.post(tap: .cgSessionEventTap)
        } else {
            down.postToPid(target.pid); up.postToPid(target.pid)
        }
        let job = DispatchWorkItem { MainActor.assumeIsolated { restorePending() } }
        pending = (snapshot,count,job)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75, execute: job)
        return true
    }
}
