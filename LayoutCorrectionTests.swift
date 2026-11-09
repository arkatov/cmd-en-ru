import Cocoa

@MainActor func runLayoutCorrectionTests() {
    func check(_ value: @autoclosure () -> Bool, _ label: String) {
        if !value() { FileHandle.standardError.write(Data(("Layout test failed: " + label + "\n").utf8)); exit(1) }
    }
    check(LayoutText.convert("Ghbdtn") == "Привет", "Layout preserves case")
    check(LayoutText.convert("руддщ") == "hello", "RU to EN")
    check(LayoutText.convert("hello 123") == "руддщ 123", "Numbers unchanged")
    let vocabulary: [String: Set<String>] = ["en": ["hello", "test", "food"], "ru": ["привет", "при", "тест"]]
    func known(_ word: String, _ language: String) -> Bool { vocabulary[language]?.contains(word) == true }
    check(LayoutText.candidate("ghb", known: known) == "при", "Unambiguous prefix corrects before word completion")
    check(LayoutText.candidate("ghbdtn", known: known) == "привет", "Wrong layout detected")
    check(LayoutText.candidate("ащщв", known: known) == "food", "Short RU wrong-layout word")
    check(LayoutText.candidate("Ghbdtn", known: { known($0.lowercased(), $1) }) == "Привет", "Title-case correction")
    check(LayoutCorrection.slice("a😀food", range: CFRange(location: 3, length: 4)) == "food", "Web field UTF16 fallback")
    check(LayoutCorrection.slice("a😀", range: CFRange(location: 1, length: 1)) == nil, "Split surrogate rejected")
    check(LayoutCorrection.slice("abc", range: CFRange(location: Int.max, length: 1)) == nil, "Invalid web ranges rejected")
    check(LayoutCorrection.slice(String(repeating: "x", count: 32769), range: CFRange(location: 0, length: 3)) == nil, "Large web fields excluded")
    check(LayoutText.candidate("hello", known: known) == nil, "Valid word preserved")
    check(LayoutText.candidate("f00bar", known: known) == nil, "Passwords and identifiers excluded")
    check(LayoutText.candidate("example.com", known: known) == nil, "URLs excluded")
    check(LayoutText.candidate("ПРИВЕТ", known: known) == nil, "Uppercase acronyms excluded")
    check(LayoutText.candidate("xyzxyzxyz", known: known) == nil, "Unknown words preserved")
    check(LayoutText.candidate("hi", known: known) == nil, "Short words preserved")
    check(LayoutShortcut(code: 49, flags: [.maskControl,.maskAlternate]).valid, "Default shortcut valid")
    check(!LayoutShortcut(code: 9, flags: [.maskControl,.maskCommand]).valid, "Dictation paste shortcut reserved")
    check(!LayoutShortcut(code: 8, flags: .maskCommand).valid, "Copy shortcut reserved")
    check(!LayoutShortcut(code: 0, flags: []).valid, "Plain typing cannot be captured")
    check(LayoutShortcut(code: 0, flags: [.maskControl,.maskAlternate]).matches(code: 0, flags: [.maskControl,.maskAlternate,.maskAlphaShift]), "Caps Lock does not break shortcut")
    let checker = NSSpellChecker.shared
    if checker.availableLanguages.contains("en"), checker.availableLanguages.contains("ru") {
        func nativeKnown(_ word: String, _ language: String) -> Bool {
            checker.checkSpelling(of: word, startingAt: 0, language: language, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
        }
        check(LayoutText.candidate("ghbdtn", known: nativeKnown) == "привет", "macOS EN to RU dictionary recognition")
        check(LayoutText.candidate("ащщв", known: nativeKnown) == "food", "macOS RU to EN dictionary recognition")
    }
    let devices = [MicrophoneDevice(id: 7, uid: "first", name: "First"), MicrophoneDevice(id: 8, uid: "second", name: "Second")]
    check(InputDevices.resolve("system", devices: devices, systemDefault: 8) == 8, "System input is the default")
    check(InputDevices.resolve("first", devices: devices, systemDefault: 8) == 7, "Explicit microphone resolved by stable UID")
    check(InputDevices.resolve("disconnected", devices: devices, systemDefault: 8) == nil, "Disconnected mic does not silently use another input")
    check(LayoutText.convert("ghbdtn vbh\nrfr ltkf") == "привет мир\nкак дела", "Whole-field conversion preserves paragraphs")
    check(LayoutText.convert("ащщв\nруддщ") == "food\nhello", "Whole-field RU to EN conversion")
    let lastWord = LayoutText.wordAtCaret("Say ghbdtn  ", caret: 12)
    check(lastWord?.word == "ghbdtn" && lastWord?.suffix == "  ", "Automatic word parsing preserves trailing spaces")
    check(lastWord?.range.location == 4 && lastWord?.range.length == 8, "Current word range is relative to caret")
    check(LayoutText.wordAtCaret("😀 ghbdtn", caret: 9)?.range.location == 3, "Word location counts UTF16")
    check(LayoutText.wordAtCaret(String(repeating: "a", count: 64), caret: 128) == nil, "Never convert a truncated preceding word")
    check(LayoutText.wordAtCaret(" ", caret: 1) == nil, "No word does not alter the field")
    check(!DictationVocabulary.initial(nil).isEmpty, "Useful vocabulary on first use")
    check(DictationVocabulary.initial("") == "", "Intentionally cleared vocabulary stays empty")
    check(DictationVocabulary.initial("MyBrand") == "MyBrand", "User vocabulary preserved")
    for symbol in ["gearshape.fill", "dot.viewfinder", "microphone.fill", "character.book.closed.fill", "character.cursor.ibeam", "cpu.fill"] {
        check(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "Requested SF Symbol exists: " + symbol)
    }
    let original = String(repeating: "a", count: 179) + "😀" + String(repeating: "я", count: 210)
    let chunks = InsertionTarget.unicodeChunks(original)
    check(chunks.allSatisfy { $0.count <= 180 }, "Bounded Unicode events")
    check(chunks.map { String(decoding: $0, as: UTF16.self) }.joined() == original, "Surrogate pairs preserved")
    check(InsertionTarget.sameSelection(nil, nil), "WebKit optional selection")
    check(!InsertionTarget.editableRole("AXButton", explicitlyEditable: false), "Noneditable targets excluded")
    check(InsertionTarget.editableRole("AXTextArea", explicitlyEditable: false), "Textareas accepted")
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    board.setString("original", forType: .string)
    let snapshot = PasteboardSnapshot(board)!
    board.clearContents(); board.setString("dictated", forType: .string)
    snapshot.restore(board, ifChangeCount: board.changeCount)
    check(board.string(forType: .string) == "original", "Clipboard restored")
    board.clearContents(); board.setString("user copy", forType: .string)
    snapshot.restore(board, ifChangeCount: board.changeCount - 1)
    check(board.string(forType: .string) == "user copy", "New clipboard content preserved")
    print("Layout, insertion and clipboard safety tests passed")
}
