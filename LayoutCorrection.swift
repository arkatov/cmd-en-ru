import Cocoa
import Carbon
import ApplicationServices

// No key log or retained word buffer. Prefer bounded range reads; web-editor
// fallback can briefly read the focused field (up to 32768 UTF-16 units).
enum LayoutText {
    static let english = Array("`qwertyuiop[]asdfghjkl;'zxcvbnm,./")
    static let russian = Array("ёйцукенгшщзхъфывапролджэячсмитьбю.")
    static func convert(_ text: String) -> String {
        let toRussian = text.unicodeScalars.filter { (65...90).contains($0.value) || (97...122).contains($0.value) }.count >= text.unicodeScalars.filter { (0x400...0x4ff).contains($0.value) }.count
        let from = toRussian ? english : russian, to = toRussian ? russian : english
        return text.map { character in
            let lower = Character(String(character).lowercased())
            guard let index = from.firstIndex(of: lower) else { return String(character) }
            let result = String(to[index])
            return String(character) != String(character).lowercased() ? result.uppercased() : result
        }.joined()
    }
    static func eligible(_ word: String) -> Bool {
        guard (3...40).contains(word.count) else { return false }
        guard word != word.uppercased(), word.dropFirst().allSatisfy({ !$0.isUppercase }) else { return false }
        let scalars = word.lowercased().unicodeScalars
        return scalars.allSatisfy { (97...122).contains($0.value) } || scalars.allSatisfy { (0x430...0x44f).contains($0.value) || $0.value == 0x451 }
    }
    static func candidate(_ word: String, known: (String, String) -> Bool) -> String? {
        guard eligible(word) else { return nil }
        let english = word.lowercased().unicodeScalars.allSatisfy { (97...122).contains($0.value) }
        let converted = convert(word)
        guard !known(word, english ? "en" : "ru"), known(converted, english ? "ru" : "en") else { return nil }
        return converted
    }
}

@MainActor enum LayoutCorrection {
    static let excluded = ["com.apple.Terminal", "com.googlecode.iterm2", "com.microsoft.VSCode", "com.apple.dt.Xcode", "dev.zed.Zed", "com.jetbrains."]
    private static var pending: DispatchWorkItem?
    private static var inputGeneration: UInt64 = 0
    static func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        guard !AppControls.shared.paused, !DictationController.shared.busy,
              event.getIntegerValueField(.eventSourceUnixProcessID) != Int64(getpid()) else { return false }
        if type == .keyDown || [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(type) { inputGeneration &+= 1; pending?.cancel(); pending = nil }
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        let modifiers = event.flags.intersection([.maskControl, .maskAlternate, .maskCommand, .maskSecondaryFn, .maskShift])
        if LayoutShortcut.current.matches(code: code, flags: event.flags) {
            if type == .keyDown && event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                DispatchQueue.main.async { convertSelection() }
            }
            return type == .keyDown || type == .keyUp
        }
        let letterCodes: Set<Int64> = [0,1,2,3,4,5,6,7,8,9,11,12,13,14,15,16,17,30,31,32,33,34,35,37,38,39,40,41,43,45,46,47,50]
        if type == .keyUp, (code == 49 || letterCodes.contains(code)), modifiers.isEmpty, UserDefaults.standard.bool(forKey: "layoutCorrection"),
           let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier {
            // Run outside the event-tap callback; slow accessibility/spelling calls
            // must never block keyboard event delivery.
            let job = DispatchWorkItem {
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
                correctPreviousWord(terminated: code == 49)
            }
            pending = job
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.035, execute: job)
        }
        return false
    }
    static func selection(_ target: InsertionTarget) -> CFRange? {
        guard let value = target.range, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var result = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &result), result.location >= 0, result.length >= 0 else { return nil }
        return result
    }
    static func text(_ target: InsertionTarget, range: CFRange) -> String? {
        var range = range; guard let value = AXValueCreate(.cfRange, &range) else { return nil }
        var output: CFTypeRef?
        if AXUIElementCopyParameterizedAttributeValue(target.element, kAXStringForRangeParameterizedAttribute as CFString, value, &output) == .success,
           let string = output as? String, string.utf16.count == range.length { return string }
        // Some web editors expose attributed ranges or AXValue instead of
        // AXStringForRange. Never read an unbounded document as a fallback.
        output = nil
        if AXUIElementCopyParameterizedAttributeValue(target.element, kAXAttributedStringForRangeParameterizedAttribute as CFString, value, &output) == .success,
           let string = (output as? NSAttributedString)?.string, string.utf16.count == range.length { return string }
        if let count = InsertionTarget.attribute(target.element, kAXNumberOfCharactersAttribute) as? Int, count > 32768 { return nil }
        guard let full = InsertionTarget.attribute(target.element, kAXValueAttribute) as? String else { return nil }
        return slice(full, range: range)
    }
    static func slice(_ text: String, range: CFRange) -> String? {
        guard text.utf16.count <= 32768, range.location >= 0, range.length >= 0,
              range.location <= text.utf16.count, range.length <= text.utf16.count - range.location,
              let bounds = Range(NSRange(location: range.location, length: range.length), in: text) else { return nil }
        let units = text as NSString
        for offset in [range.location, range.location + range.length] where offset > 0 && offset < units.length {
            if (0xDC00...0xDFFF).contains(units.character(at: offset)) && (0xD800...0xDBFF).contains(units.character(at: offset - 1)) { return nil }
        }
        return String(text[bounds])
    }

    static func replace(_ target: InsertionTarget, range: CFRange, expected: String, replacement: String) {
        guard target.stillFocused(), text(target, range: range) == expected else { return }
        var range = range
        guard let value = AXValueCreate(.cfRange, &range),
              AXUIElementSetAttributeValue(target.element, kAXSelectedTextRangeAttribute as CFString, value) == .success else { return }
        let stamp = inputGeneration
        Task { @MainActor in
            for attempt in 0..<5 {
                if attempt > 0 { try? await Task.sleep(nanoseconds: 10_000_000) }
                guard inputGeneration == stamp, target.stillFocused(compareSelection: false),
                      text(target, range: range) == expected else { return }
                guard let selected = InsertionTarget.capture(), InsertionTarget.sameSelection(value, selected.range) else { continue }
                // Paste uses the app's normal editing/undo path. A successful AX
                // setter alone does not prove a React/contenteditable state update.
                if ClipboardPaste.insert(replacement, into: selected) {
                    choose(replacement.unicodeScalars.contains { (0x400...0x4ff).contains($0.value) } ? "ru" : "en")
                } else if selected.stillFocused(), let original = target.range {
                    AXUIElementSetAttributeValue(target.element, kAXSelectedTextRangeAttribute as CFString, original)
                }
                return
            }
        }
    }

    static func convertSelection() {
        guard let target = InsertionTarget.capture(), let range = selection(target), (1...4096).contains(range.length),
              let original = text(target, range: range) else { return }
        replace(target, range: range, expected: original, replacement: LayoutText.convert(original))
    }
    static func correctPreviousWord(terminated: Bool) {
        guard let target = InsertionTarget.capture(), !excluded.contains(where: { target.bundleID.hasPrefix($0) }),
              let range = selection(target), range.length == 0, range.location > 1 else { return }
        let start = max(0, range.location - 64)
        guard let preceding = text(target, range: CFRange(location: start, length: range.location - start)) else { return }
        guard !terminated || preceding.hasSuffix(" ") else { return }
        let body = terminated ? preceding.dropLast() : preceding[...]
        let word = String(body.split(whereSeparator: { $0.isWhitespace }).last ?? "")
        // Never convert a truncated token at the start of the bounded window.
        guard word.utf16.count < body.utf16.count || start == 0 else { return }
        guard word.count >= 3 else { return }
        let checker = NSSpellChecker.shared
        let available = checker.availableLanguages
        func known(_ word: String, _ language: String) -> Bool {
            guard let code = available.first(where: { $0 == language || $0.hasPrefix(language + "_") || $0.hasPrefix(language + "-") }) else { return false }
            return checker.checkSpelling(of: word, startingAt: 0, language: code, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
        }
        // Both dictionaries must be installed; unknown source language is not
        // evidence of a layout mistake.
        guard ["en", "ru"].allSatisfy({ prefix in available.contains { $0 == prefix || $0.hasPrefix(prefix + "_") || $0.hasPrefix(prefix + "-") } }),
              let replacement = LayoutText.candidate(word, known: known) else { return }
        let suffix = terminated ? " " : ""
        replace(target, range: CFRange(location: range.location - word.utf16.count - suffix.utf16.count, length: word.utf16.count + suffix.utf16.count), expected: word + suffix, replacement: replacement + suffix)
    }
}
