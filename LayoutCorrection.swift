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
    struct WordAtCaret {
        let original: String
        let word: String
        let suffix: String
        let range: CFRange
    }
    static func wordAtCaret(_ preceding: String, caret: Int) -> WordAtCaret? {
        guard caret >= preceding.utf16.count else { return nil }
        let suffix = String(preceding.reversed().prefix(while: { $0.isWhitespace }).reversed())
        let body = preceding.dropLast(suffix.count)
        guard let token = body.split(whereSeparator: { $0.isWhitespace }).last else { return nil }
        let word = String(token)
        let windowStart = caret - preceding.utf16.count
        guard word.utf16.count < body.utf16.count || windowStart == 0 else { return nil }
        let original = word + suffix
        return WordAtCaret(original: original, word: word, suffix: suffix,
                           range: CFRange(location: caret - original.utf16.count, length: original.utf16.count))
    }
    static func eligible(_ word: String) -> Bool {
        guard (3...40).contains(word.count) else { return false }
        guard word != word.uppercased(), word.dropFirst().allSatisfy({ !$0.isUppercase }) else { return false }
        let lower = word.lowercased()
        let russian = lower.unicodeScalars.allSatisfy { (0x430...0x44f).contains($0.value) || $0.value == 0x451 }
        // In the EN layout these physical letter keys produce punctuation:
        // ` [ ] ; ' , .  →  ё х ъ ж э б ю. Slash maps to punctuation, not a letter.
        let englishKeys = lower.allSatisfy { english.dropLast().contains($0) }
            && lower.unicodeScalars.contains { (97...122).contains($0.value) }
        return russian || englishKeys
    }
    static func candidate(_ word: String, completed: Bool = true, known: (String, String) -> Bool, hasCompletion: (String, String) -> Bool = { _, _ in false }) -> String? {
        guard eligible(word) else { return nil }
        let english = word.lowercased().unicodeScalars.contains { (97...122).contains($0.value) }
        let converted = convert(word)
        let source = english ? "en" : "ru"
        guard !known(word, source), known(converted, english ? "ru" : "en"),
              completed || !hasCompletion(word, source) else { return nil }
        return converted
    }
}

@MainActor enum LayoutCorrection {
    static let excluded = ["com.apple.Terminal", "com.googlecode.iterm2", "com.microsoft.VSCode", "com.apple.dt.Xcode", "dev.zed.Zed", "com.jetbrains."]
    private static var pending: DispatchWorkItem?
    private static var inputGeneration: UInt64 = 0
    static func invalidatePending() { inputGeneration &+= 1; pending?.cancel(); pending = nil }
    static func handle(_ input: KeyInput) -> Bool {
        let type = input.type
        guard !AppControls.shared.paused, !DictationController.shared.inputHookFault, !DictationController.shared.busy,
              !input.own else { return false }
        if type == .keyDown || [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(type) { inputGeneration &+= 1; pending?.cancel(); pending = nil }
        let code = input.code
        let modifiers = input.flags.intersection([.maskControl, .maskAlternate, .maskCommand, .maskSecondaryFn, .maskShift])
        if type == .keyDown, code == 6, modifiers == .maskCommand, !input.repeated { CorrectionLearning.shared.afterUndo() }
        if LayoutShortcut.current.matches(code: code, flags: input.flags) {
            if type == .keyDown && !input.repeated {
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
        AXUIElementSetMessagingTimeout(target.element, 0.03)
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

    static func replace(_ target: InsertionTarget, range: CFRange, expected: String, replacement: String, kind: CorrectionKind? = nil) {
        guard target.stillFocused(), text(target, range: range) == expected else { return }
        var range = range
        guard let value = AXValueCreate(.cfRange, &range) else { return }
        // Already-selected text must not require a selection setter: several web
        // editors expose a readable selection but reject AXSetSelectedTextRange.
        if !InsertionTarget.sameSelection(value, target.range) {
            guard AXUIElementSetAttributeValue(target.element, kAXSelectedTextRangeAttribute as CFString, value) == .success else { return }
        }
        let stamp = inputGeneration
        Task { @MainActor in
            for attempt in 0..<5 {
                if attempt > 0 { try? await Task.sleep(nanoseconds: 10_000_000) }
                guard !AppControls.shared.paused, !DictationController.shared.inputHookFault, !DictationController.shared.busy, inputGeneration == stamp, target.stillFocused(compareSelection: false),
                      text(target, range: range) == expected else { return }
                guard let selected = InsertionTarget.capture(), InsertionTarget.sameSelection(value, selected.range) else { continue }
                // Paste uses the app's normal editing/undo path. A successful AX
                // setter alone does not prove a React/contenteditable state update.
                let selectedText = InsertionTarget.attribute(selected.element, kAXSelectedTextAttribute) as? String
                if let selectedText, selectedText != expected { continue }
                if ClipboardPaste.insert(replacement, into: selected, expectedSelection: selectedText == nil ? nil : expected) {
                    if let kind { CorrectionLearning.shared.applied(target: selected, range: range, source: expected, replacement: replacement, kind: kind) }
                    choose(replacement.unicodeScalars.contains { (0x400...0x4ff).contains($0.value) } ? "ru" : "en")
                } else if selected.stillFocused(), let original = target.range {
                    AXUIElementSetAttributeValue(target.element, kAXSelectedTextRangeAttribute as CFString, original)
                }
                return
            }
        }
    }

    static let maximumFieldLength = 32768
    static func fullFieldText(_ target: InsertionTarget) -> String? {
        if let count = InsertionTarget.attribute(target.element, kAXNumberOfCharactersAttribute) as? Int {
            guard count > 0, count <= maximumFieldLength else { return nil }
            if let string = text(target, range: CFRange(location: 0, length: count)) { return string }
        }
        guard let string = InsertionTarget.attribute(target.element, kAXValueAttribute) as? String,
              !string.isEmpty, string.utf16.count <= maximumFieldLength else { return nil }
        return string
    }
    static func convertSelection() {
        guard let target = InsertionTarget.capture() else { return }
        guard !["com.apple.Terminal", "com.googlecode.iterm2"].contains(where: { target.bundleID.hasPrefix($0) }) else { return }
        if let range = selection(target), range.length > 0 {
            guard range.length <= maximumFieldLength, let original = text(target, range: range) else { return }
            replace(target, range: range, expected: original, replacement: LayoutText.convert(original))
            return
        }
        if let selected = InsertionTarget.attribute(target.element, kAXSelectedTextAttribute) as? String, !selected.isEmpty {
            guard selected.utf16.count <= maximumFieldLength else { return }
            let replacement = LayoutText.convert(selected)
            if ClipboardPaste.insert(replacement, into: target, expectedSelection: selected) {
                choose(replacement.unicodeScalars.contains { (0x400...0x4ff).contains($0.value) } ? "ru" : "en")
            }
            return
        }
        guard let full = fullFieldText(target), target.stillFocused(),
              let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) else { return }
        let stamp = inputGeneration
        // Select All follows the editor's normal responder path, including web
        // fields that reject setting an AX selection range.
        down.flags = .maskCommand; up.flags = .maskCommand
        down.postToPid(target.pid); up.postToPid(target.pid)
        Task { @MainActor in
            for attempt in 0..<8 {
                if attempt > 0 { try? await Task.sleep(nanoseconds: 10_000_000) }
                guard inputGeneration == stamp, !AppControls.shared.paused, !DictationController.shared.inputHookFault,
                      target.stillFocused(compareSelection: false), let selected = InsertionTarget.capture(),
                      selected.pid == target.pid, CFEqual(selected.element, target.element) else { return }
                let selectedText = InsertionTarget.attribute(selected.element, kAXSelectedTextAttribute) as? String
                let range = selection(selected)
                let hasRange = range?.location == 0 && range?.length == full.utf16.count
                guard selectedText == full || (hasRange && text(selected, range: CFRange(location: 0, length: full.utf16.count)) == full) else { continue }
                let replacement = LayoutText.convert(full)
                if ClipboardPaste.insert(replacement, into: selected, expectedSelection: selectedText == full ? full : nil) {
                    choose(replacement.unicodeScalars.contains { (0x400...0x4ff).contains($0.value) } ? "ru" : "en")
                }
                return
            }
        }
    }
    static func correctPreviousWord(terminated: Bool) {
        guard let target = InsertionTarget.capture(), !target.isFilenameField, !excluded.contains(where: { target.bundleID.hasPrefix($0) }),
              let range = selection(target), range.length == 0, range.location > 1 else { return }
        let start = max(0, range.location - 64)
        guard let preceding = text(target, range: CFRange(location: start, length: range.location - start)) else { return }
        guard !terminated || preceding.hasSuffix(" ") else { return }
        guard let token = LayoutText.wordAtCaret(preceding, caret: range.location),
              token.suffix.allSatisfy({ $0 == " " }), token.word.count >= 3 else { return }
        let word = token.word
        if CorrectionLearning.shared.protects(word) { if terminated { CorrectionLearning.shared.record("protected") }; return }
        let checker = NSSpellChecker.shared
        let available = checker.availableLanguages
        func known(_ word: String, _ language: String) -> Bool {
            guard let code = available.first(where: { $0 == language || $0.hasPrefix(language + "_") || $0.hasPrefix(language + "-") }) else { return false }
            return checker.checkSpelling(of: word, startingAt: 0, language: code, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
        }
        // Both dictionaries must be installed; unknown source language is not
        // evidence of a layout mistake.
        guard ["en", "ru"].allSatisfy({ prefix in available.contains { $0 == prefix || $0.hasPrefix(prefix + "_") || $0.hasPrefix(prefix + "-") } }) else { return }
        let layout = LayoutText.candidate(word, completed: terminated, known: known, hasCompletion: { partial, language in
            !(checker.completions(forPartialWordRange: NSRange(location: 0, length: partial.utf16.count), in: partial, language: language, inSpellDocumentWithTag: 0) ?? []).isEmpty
        })
        let replacement = layout ?? SpellingCorrection.candidate(word, completed: terminated,
            known: { known($0, "ru") },
            guesses: { checker.guesses(forWordRange: NSRange(location: 0, length: $0.utf16.count), in: $0, language: "ru", inSpellDocumentWithTag: 0) ?? [] },
            preferred: { checker.correction(forWordRange: NSRange(location: 0, length: $0.utf16.count), in: $0, language: "ru", inSpellDocumentWithTag: 0) })
        guard let replacement else { if terminated { CorrectionLearning.shared.record("unchanged") }; return }
        replace(target, range: token.range, expected: token.original, replacement: replacement + token.suffix, kind: layout == nil ? .spelling : .layout)
    }
}
