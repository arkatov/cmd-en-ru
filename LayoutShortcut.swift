import Cocoa

struct LayoutShortcut: Equatable {
    let code: Int64
    let flags: CGEventFlags
    static let modifierMask: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand, .maskShift]
    static var current: LayoutShortcut {
        let defaults = UserDefaults.standard
        return LayoutShortcut(code: (defaults.object(forKey: "layoutShortcutCode") as? Int64) ?? 49,
                              flags: CGEventFlags(rawValue: (defaults.object(forKey: "layoutShortcutFlags") as? UInt64) ?? (CGEventFlags.maskControl.rawValue | CGEventFlags.maskAlternate.rawValue)))
    }
    static func keyName(_ code: Int64) -> String? {
        let names: [Int64: String] = [0:"A",1:"S",2:"D",3:"F",4:"H",5:"G",6:"Z",7:"X",8:"C",9:"V",11:"B",12:"Q",13:"W",14:"E",15:"R",16:"Y",17:"T",18:"1",19:"2",20:"3",21:"4",22:"6",23:"5",24:"=",25:"9",26:"7",27:"−",28:"8",29:"0",30:"]",31:"O",32:"U",33:"[",34:"I",35:"P",36:"Return",37:"L",38:"J",39:"'",40:"K",41:";",42:"\\",43:",",44:"/",45:"N",46:"M",47:".",48:"Tab",49:"Space",50:"`",51:"Delete",123:"←",124:"→",125:"↓",126:"↑"]
        return names[code]
    }
    var label: String {
        var parts: [String] = []
        for (flag, glyph) in [(CGEventFlags.maskControl,"⌃"),(.maskAlternate,"⌥"),(.maskShift,"⇧"),(.maskCommand,"⌘")] where flags.contains(flag) { parts.append(glyph) }
        parts.append(Self.keyName(code) ?? "?")
        return parts.joined(separator: " ")
    }
    var valid: Bool {
        guard Self.keyName(code) != nil, !flags.intersection([.maskControl,.maskAlternate,.maskCommand]).isEmpty else { return false }
        // Keep standard app editing/navigation commands and dictation shortcuts.
        if flags == .maskCommand { return false }
        if code == 9 && flags == [.maskControl,.maskCommand] { return false }
        return true
    }
    func matches(code: Int64, flags: CGEventFlags) -> Bool {
        self.code == code && flags.intersection(Self.modifierMask) == self.flags && !flags.contains(.maskSecondaryFn)
    }
}

@MainActor final class ShortcutRecorder: ObservableObject {
    static let shared = ShortcutRecorder()
    @Published private(set) var recording = false
    @Published private(set) var revision = 0
    @Published private(set) var invalid = false
    private var monitor: Any?
    private var observers: [NSObjectProtocol] = []
    func begin() {
        cancel(); recording = true; invalid = false
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self else { return event }
                if event.keyCode == 53 {
                    self.cancel()
                    return event.modifierFlags.contains(.command) && event.modifierFlags.contains(.option) ? event : nil
                }
                let shortcut = LayoutShortcut(code: Int64(event.keyCode), flags: CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue)).intersection(LayoutShortcut.modifierMask))
                guard shortcut.valid, !event.modifierFlags.contains(.function) else { self.invalid = true; return nil }
                UserDefaults.standard.set(shortcut.code, forKey: "layoutShortcutCode")
                UserDefaults.standard.set(shortcut.flags.rawValue, forKey: "layoutShortcutFlags")
                self.revision += 1; self.cancel(); return nil
            }
        }
        if monitor == nil { recording = false; return }
        for name in [NSApplication.didResignActiveNotification, NSWindow.didResignKeyNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.cancel() }
            })
        }
    }
    func cancel() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        monitor = nil; recording = false; invalid = false
    }
}
