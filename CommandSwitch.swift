import Cocoa
import CoreGraphics

struct TapState {
    var candidate: CGKeyCode? = nil
    var began: UInt64 = 0
    mutating func reset() { candidate = nil }
    mutating func handle(_ type: CGEventType, code: CGKeyCode, flags: CGEventFlags, time: UInt64) -> String? {
        if type != .flagsChanged { reset(); return nil }
        guard code == 54 || code == 55 else { reset(); return nil }
        let own: UInt64 = code == 55 ? 0x8 : 0x10 // NX_DEVICELCMDKEYMASK / NX_DEVICERCMDKEYMASK
        let other: UInt64 = code == 55 ? 0x10 : 0x8
        let deviceFlags = flags.rawValue & (own | other)
        let pressed = deviceFlags == 0 ? flags.contains(.maskCommand) : flags.rawValue & own != 0
        if pressed {
            if let candidate, candidate != code { reset(); return nil }
            let conflicting: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskSecondaryFn]
            if flags.rawValue & other == 0 && flags.intersection(conflicting).isEmpty {
                candidate = code; began = time
            } else { reset() }
            return nil
        }
        defer { reset() }
        guard candidate == code, time >= began else { return nil }
        return code == 55 ? "en" : "ru"
    }
}


// Retry only while the same app remains focused and before any further input.
// Save panels can restore their input source after the initial selection.
@MainActor enum LanguageSwitch {
    private static var generation: UInt64 = 0
    static func cancelPending() { generation &+= 1 }
    static func enqueue(_ language: String, select: @escaping (String) -> Void = { choose($0, force: true) }) {
        cancelPending()
        guard !AppControls.shared.paused else { return }
        let stamp = generation
        LayoutCorrection.invalidatePending()
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        // Already on the main actor in the passive observer. Do not queue the
        // initial request: the next typed character must not cancel this tap.
        select(language)
        Task { @MainActor in
            for _ in 0..<2 {
                try? await Task.sleep(nanoseconds: 80_000_000)
                guard generation == stamp, !AppControls.shared.paused,
                      NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
                select(language)
            }
        }
    }
}
