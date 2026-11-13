import Cocoa

@MainActor func runLayoutCorrectionTests() {
    func check(_ value: @autoclosure () -> Bool, _ label: String) {
        if !value() { FileHandle.standardError.write(Data(("Layout test failed: " + label + "\n").utf8)); exit(1) }
    }
    check(LayoutText.convert("Ghbdtn") == "Привет", "Layout preserves case")
    check(LayoutText.convert("руддщ") == "hello", "RU to EN")
    check(LayoutText.convert("hello 123") == "руддщ 123", "Numbers unchanged")
    let vocabulary: [String: Set<String>] = ["en": ["hello", "test", "food"], "ru": ["привет", "при", "тест", "ошибка", "будет", "хлеб", "жизнь", "это", "юля", "ёжик"]]
    func known(_ word: String, _ language: String) -> Bool { vocabulary[language]?.contains(word) == true }
    check(LayoutText.candidate("ghb", known: known) == "при", "Unambiguous prefix corrects before word completion")
    check(LayoutText.candidate("ghbdtn", known: known) == "привет", "Wrong layout detected")
    check(LayoutText.candidate("ащщв", known: known) == "food", "Short RU wrong-layout word")
    check(LayoutText.candidate("Ghbdtn", known: { known($0.lowercased(), $1) }) == "Привет", "Title-case correction")
    let punctuationWords = ["jib,rf": "ошибка", ",eltn": "будет", "[kt,": "хлеб", ";bpym": "жизнь", "'nj": "это", ".kz": "юля", "`;br": "ёжик"]
    for (typed, expected) in punctuationWords {
        check(LayoutText.candidate(typed, known: known) == expected, "Physical punctuation key maps to a Russian letter: " + typed)
    }
    check(LayoutText.candidate("Jib,rf", known: { known($0.lowercased(), $1) }) == "Ошибка", "Punctuation word preserves title case")
    check(LayoutText.candidate("helloпривет", known: known) == nil, "Mixed scripts are not mistaken for a keyboard layout")
    check(LayoutText.candidate("...", known: known) == nil, "Punctuation alone is preserved")
    check(LayoutText.candidate("hello,world", known: known) == nil, "Ordinary punctuation is not a correction by itself")
    check(LayoutText.candidate("name@example.com", known: known) == nil, "Email is preserved")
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
        check(LayoutText.candidate("jib,rf", known: nativeKnown) == "ошибка", "macOS recognizes a word containing an EN punctuation key")
        check(LayoutText.candidate("[kt,", known: nativeKnown) == "хлеб", "macOS recognizes multiple punctuation letter keys")
    }
    func spelling(_ word: String, completed: Bool = true) -> String? {
        SpellingCorrection.candidate(word, completed: completed, known: { ["корова", "какова", "привет", "ошибка", "ошибки", "понадобится"].contains($0) },
            guesses: { $0 == "карова" ? ["какова", "Кирова", "корова"] : ["ошибка", "ошибки"] }, preferred: { $0 == "ошибк" ? "ошибка" : nil })
    }
    check(spelling("карова") == "корова", "Russian vowel error is ranked ahead of consonant changes")
    check(spelling("Карова,") == "Корова,", "Spelling preserves case and trailing punctuation")
    for (typed, expected) in SpellingCorrection.prepositions { check(spelling(typed) == expected, "Hyphenated preposition") }
    check(spelling("понад", completed: false) == nil, "Never correct an unfinished prefix")
    check(spelling("понадобится") == nil, "Longer word survives preposition correction")
    check(spelling("ошибк") == "ошибка", "Native automatic correction resolves equal-cost suggestions")
    check(spelling("КАРОВА") == nil, "Uppercase abbreviations preserved")
    check(spelling("user@example.com") == nil, "Spelling never changes email")
    check(SpellingCorrection.cost("карова", "корова") < SpellingCorrection.cost("карова", "какова"), "Phonetic vowel confusion has lower cost")
    if checker.availableLanguages.contains("ru") {
        func nativeSpelling(_ word: String) -> String? {
            SpellingCorrection.candidate(word, completed: true,
                known: { checker.checkSpelling(of: $0, startingAt: 0, language: "ru", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound },
                guesses: { checker.guesses(forWordRange: NSRange(location: 0, length: $0.utf16.count), in: $0, language: "ru", inSpellDocumentWithTag: 0) ?? [] },
                preferred: { checker.correction(forWordRange: NSRange(location: 0, length: $0.utf16.count), in: $0, language: "ru", inSpellDocumentWithTag: 0) })
        }
        for (typed, expected) in ["карова": "корова", "изза": "из-за", "изпод": "из-под", "понад": "по-над", "превет": "привет", "ошибк": "ошибка"] {
            check(nativeSpelling(typed) == expected, "Native spelling: " + typed)
        }
    }
    check(InsertionTarget.filenameField(bundleID: "com.apple.TextEdit", identifier: "saveAsNameTextField"), "Save names are not automatically rewritten")
    check(InsertionTarget.filenameField(bundleID: "com.apple.finder", identifier: ""), "Finder names are preserved")
    check(!InsertionTarget.filenameField(bundleID: "com.apple.Safari", identifier: "message"), "Ordinary text fields remain eligible")
    if checker.availableLanguages.contains("ru"), checker.availableLanguages.contains("en") {
        func nativeKnown(_ w: String, _ l: String) -> Bool { checker.checkSpelling(of: w, startingAt: 0, language: l, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound }
        for word in ["ассистент", "ассистента", "images"] {
            for n in 3...word.count {
                let prefix = String(word.prefix(n))
                check(LayoutText.candidate(prefix, completed: false, known: nativeKnown, hasCompletion: {
                    !(checker.completions(forPartialWordRange: NSRange(location: 0, length: $0.utf16.count), in: $0, language: $1, inSpellDocumentWithTag: 0) ?? []).isEmpty
                }) == nil, "Valid word prefixes must not switch layout: " + prefix)
            }
        }
        for word in ["котейка", "котейки", "медведик", "медведика"] {
            check(SpellingCorrection.candidate(word, completed: true, known: { nativeKnown($0, "ru") }, guesses: { _ in ["корейка", "медведи"] }, preferred: { _ in "корейка" }) == nil, "Affectionate form must be preserved: " + word)
        }
    }
    var learned = CorrectionProfile()
    check(!learned.protects("котейка"), "No implicit learned exception")
    learned.reject("котейка "); learned.count("undone")
    check(learned.protects("Котейка"), "Confirmed undo protects word across case")
    check(!learned.protects("корейка"), "Learning does not protect the replacement")
    let encoded = try! JSONEncoder().encode(learned)
    check(!String(decoding: encoded, as: UTF8.self).contains("котейка"), "Persisted profile contains no plain input word")
    let restored = try! JSONDecoder().decode(CorrectionProfile.self, from: encoded)
    check(restored.protects("котейка"), "Learning survives profile reload")
    learned.reset(); check(!learned.protects("котейка") && learned.counts.isEmpty, "Learning can be cleared")
    learned.reject("password123"); check(learned.ignored.isEmpty, "Non-word identifiers are not learned")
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
    check(InsertionTarget.prefersClipboard(bundleID: "com.openai.codex"), "Codex must use the editor paste path")
    check(InsertionTarget.prefersClipboard(bundleID: "com.apple.Safari"), "Safari paste regression")
    for bundleID in ["ru.keepcoder.Telegram", "org.telegram.desktop", "com.tdesktop.Telegram"] {
        check(InsertionTarget.prefersClipboard(bundleID: bundleID), "Telegram uses the editor paste path")
    }
    check(!InsertionTarget.prefersClipboard(bundleID: "com.apple.TextEdit"), "Native editors retain native insertion")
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
