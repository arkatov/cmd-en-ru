import Cocoa

@MainActor func runLayoutCorrectionTests() {
    func check(_ value: @autoclosure () -> Bool, _ label: String) { precondition(value(), label) }
    check(LayoutText.convert("Ghbdtn") == "Привет", "Layout preserves case")
    check(LayoutText.convert("руддщ") == "hello", "RU to EN")
    check(LayoutText.convert("hello 123") == "руддщ 123", "Numbers unchanged")
    let vocabulary: [String: Set<String>] = ["en": ["hello", "test"], "ru": ["привет", "тест"]]
    func known(_ word: String, _ language: String) -> Bool { vocabulary[language]?.contains(word) == true }
    check(LayoutText.candidate("ghbdtn", known: known) == "привет", "Wrong layout detected")
    check(LayoutText.candidate("hello", known: known) == nil, "Valid word preserved")
    check(LayoutText.candidate("f00bar", known: known) == nil, "Passwords and identifiers excluded")
    check(LayoutText.candidate("example.com", known: known) == nil, "URLs excluded")
    check(LayoutText.candidate("ПРИВЕТ", known: known) == nil, "Uppercase acronyms excluded")
    check(LayoutText.candidate("xyzxyzxyz", known: known) == nil, "Unknown words preserved")
    check(LayoutText.candidate("hi", known: known) == nil, "Short words preserved")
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
