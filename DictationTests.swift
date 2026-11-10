import Foundation
import CoreGraphics

func runDictationTests() {
    func check(_ condition: @autoclosure () -> Bool, _ label: String) { precondition(condition(), "Dictation: " + label) }
    check(!AudioConfiguration.interrupted(recording: true, ownEngine: true, running: true), "Running microphone survives startup configuration notification")
    check(!AudioConfiguration.interrupted(recording: true, ownEngine: false, running: false), "Other audio engines cannot cancel microphone")
    check(AudioConfiguration.interrupted(recording: true, ownEngine: true, running: false), "Stopped capture engine reports interruption")
    var keys = FnGesture()
    let fn = CGEventFlags.maskSecondaryFn
    check(keys.handle(.flagsChanged, code: 63, flags: fn, busy: false, enabled: true).0 == .down, "Fn down")
    check(keys.handle(.flagsChanged, code: 63, flags: [], busy: true, enabled: true).0 == .up, "Fn release")
    _ = keys.handle(.flagsChanged, code: 63, flags: fn, busy: false, enabled: true)
    let space = keys.handle(.keyDown, code: 49, flags: fn, busy: false, enabled: true)
    check(space.0 == .toggle && space.1, "Fn Space consumed")
    check(keys.handle(.keyDown, code: 49, flags: fn, busy: true, enabled: true, repeatKey: true).0 == nil, "repeat not toggled")
    check(keys.handle(.keyUp, code: 49, flags: [], busy: true, enabled: true).1, "Space release consumed")
    check(keys.handle(.keyDown, code: 53, flags: [], busy: true, enabled: true).0 == .cancel, "Escape cancels")
    check(!keys.handle(.keyDown, code: 53, flags: [], busy: false, enabled: true).1, "idle Escape preserved")
    keys = FnGesture()
    check(keys.handle(.keyDown, code: 9, flags: [.maskCommand, .maskControl], busy: false, enabled: true).0 == .paste, "paste shortcut")
    check(keys.handle(.keyDown, code: 9, flags: .maskCommand, busy: false, enabled: true).0 == nil, "ordinary paste preserved")
    check(keys.handle(.flagsChanged, code: 63, flags: fn, busy: false, enabled: false).0 == nil, "disabled Fn preserved")
    check(TextSafety.corrected("", original: "Привет") == "Привет", "empty result rejected")
    check(TextSafety.corrected("Стоимость 100 рублей.", original: "Стоимость 10 рублей") == "Стоимость 10 рублей", "number changes rejected")
    check(TextSafety.corrected("Цена 3,5 рубля.", original: "цена 3,5 рубля") == "Цена 3,5 рубля.", "decimal preserved")
    check(TextSafety.corrected("<think>reason</think>answer", original: "Привет") == "Привет", "reasoning rejected")
    check(TextSafety.chat("Привет, как дела.") == "привет, как дела", "chat lowercase and final period")
    check(TextSafety.chat("Как дела?") == "как дела?", "question retained")
    check(TextSafety.chat("Подожди...") == "подожди...", "ellipsis retained")
    check(TextSafety.chat("Цена 3,5.") == "цена 3,5", "chat decimal retained")
    check(TextSafety.chat("") == "", "empty chat")
    for (input, expected) in [
        ("Привет, это проверка.", "Привет, это проверка"),
        ("Hello world.", "Hello world"),
        ("Первое предложение. Второе предложение.", "Первое предложение. Второе предложение."),
        ("Всё хорошо? Продолжим.", "Всё хорошо? Продолжим."),
        ("Как дела?", "Как дела?"), ("Отлично!", "Отлично!"),
        ("Подожди...", "Подожди..."), ("Подожди…", "Подожди…"),
        ("Цена 3.5 рубля.", "Цена 3.5 рубля"),
        ("Мне ответил Дима А.", "Мне ответил Дима А."),
        ("Сайт https://example.com.", "Сайт https://example.com."),
        ("Первая строка\nВторая строка.", "Первая строка\nВторая строка."),
        ("", ""), (".", ".")
    ] {
        check(TextSafety.dictationText(input, omitSingleSentencePeriod: true) == expected, "Single-sentence punctuation: " + input)
        check(TextSafety.dictationText(input, omitSingleSentencePeriod: false) == input, "Disabled punctuation option preserves text")
    }

    for (input, expected) in [
        ("Да.", "да"), ("Ок.", "ок"), ("Супер!", "супер!"),
        ("Давай делаем.", "давай делаем"), ("Hello there.", "hello there"),
        ("Как дела?", "как дела?"), ("Что?", "что?"), ("Да…", "да…"),
        ("Давай это сделаем.", "Давай это сделаем."),
        ("Привет. Пока.", "Привет. Пока."),
        ("GitHub.", "GitHub"), ("Дима Аркатов.", "Дима Аркатов"),
        ("Дима.", "Дима"), ("Димас.", "димас"), ("", "")
    ] {
        check(TextSafety.dictationText(input, omitSingleSentencePeriod: false, lowercaseShortPhrases: true, vocabulary: "GitHub\nДима Аркатов") == expected, "Short phrase option: " + input)
        check(TextSafety.dictationText(input, omitSingleSentencePeriod: false) == input, "Disabled short phrase option preserves text")
    }
    check(TextSafety.dictationText("Давай делаем.", omitSingleSentencePeriod: true) == "Давай делаем", "Period option does not lowercase")
    check(TextSafety.dictationText("Давай это сделаем.", omitSingleSentencePeriod: true, lowercaseShortPhrases: true) == "Давай это сделаем", "Independent options compose")
    check(TextSafety.useChat(mode: "auto", bundleID: "ru.keepcoder.Telegram"), "Telegram auto")
    check(!TextSafety.useChat(mode: "auto", bundleID: "com.apple.TextEdit"), "ordinary editor unchanged")
    check(!TextSafety.useChat(mode: "off", bundleID: "ru.keepcoder.Telegram"), "chat disabled")
    check(TextSafety.corrected("Конечно! Вот ответ на ваш вопрос.", original: "Я не переводил деньги.") == "Я не переводил деньги.", "large rewrite rejected")
    check(TextSafety.corrected("Привет, Дима!", original: "превет дима") == "Привет, Дима!", "spelling and punctuation allowed")
    check(TextSafety.chat("Напиши мне на dima@example.com.") == "напиши мне на dima@example.com.", "email preserved with lowercase start")
    keys = FnGesture()
    check(keys.handle(.flagsChanged, code: 123, flags: fn, busy: false, enabled: true).0 == nil, "navigation flags do not start recording")
    check(!AudioGate.hasSpeech(Array(repeating: 0, count: 16000)), "silence not transcribed")
    check(!AudioGate.hasSpeech(Array(repeating: 0.5, count: 1000)), "short tap not transcribed")
    check(AudioGate.hasSpeech(Array(repeating: 0.05, count: 8000)), "audible input accepted")
    print("All dictation safety and gesture tests passed")
}
