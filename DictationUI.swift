import Cocoa
import SwiftUI
import AVFoundation

private final class SettingsNavigation: ObservableObject {
    @Published var selection: String
    @Published var hover = false
    @Published var modelInfo: ModelKind?
    @Published var showLicenses = false
    init(_ selection: String = "dictation") { self.selection = selection }
}

struct SettingsShell: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.controlActiveState) private var controlActiveState
    @ObservedObject private var language = UILanguage.shared
    @ObservedObject private var dictation = DictationController.shared
    @ObservedObject private var models = SpeechModels.shared
    @ObservedObject private var learning = CorrectionLearning.shared
    @AppStorage("correctionLearningEnabled") private var learnCorrections = true
    @ObservedObject private var microphones = MicrophoneDevices.shared
    @AppStorage("dictationMicrophone") private var selectedMicrophone = "system"
    @ObservedObject private var shortcutRecorder = ShortcutRecorder.shared
    @StateObject private var navigationState: SettingsNavigation
    init(selection: String = "dictation") { _navigationState = StateObject(wrappedValue: SettingsNavigation(selection)) }
    @AppStorage("layoutCorrection") private var layoutCorrection = false
    @AppStorage("interfaceLanguage") private var interfaceLanguage = "en"
    @AppStorage("hideLanguageDot") private var hideDot = false
    @AppStorage("dictationEnabled") private var enabled = false
    @AppStorage("hideDictationBar") private var hideBar = false
    @AppStorage("disableTextCorrection") private var disableCorrection = false
    @AppStorage("speechLanguage") private var speechLanguage = "auto"
    @AppStorage("lowercaseShortDictation") private var lowercaseShortDictation = false
    @AppStorage("omitSingleSentencePeriod") private var omitSingleSentencePeriod = false
    @AppStorage("chatMode") private var chatMode = "auto"
    @AppStorage("dictationVocabulary") private var vocabulary = DictationVocabulary.examples
    @AppStorage("dotSize") private var dotSize = 14.0
    @AppStorage("dotOffset") private var dotOffset = -14.0
    private var sidebarColor: Color { colorScheme == .dark ? Color(.sRGB, red: 47/255, green: 47/255, blue: 47/255) : Color(white: 0.93) }
    private var pageColor: Color { colorScheme == .dark ? Color(.sRGB, red: 37/255, green: 37/255, blue: 37/255) : Color(white: 0.97) }
    private var cardColor: Color { colorScheme == .dark ? Color(.sRGB, red: 24/255, green: 24/255, blue: 24/255) : .white }
    private func l(_ en: String, _ ru: String) -> String { language.text(en, ru) }
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Color.clear.frame(height: 16)
                navigation("general", "gearshape.fill", l("General", "Основные"))
                navigation("indicator", "dot.viewfinder", l("Indicator", "Индикатор"))
                navigation("layout", "character.cursor.ibeam", l("Layout", "Раскладка"))
                navigation("dictation", "microphone.fill", l("Dictation", "Диктовка"))
                navigation("dictionary", "character.book.closed.fill", l("Dictionary", "Словарь"))
                navigation("models", "cpu.fill", l("Models", "Модели"))
                Spacer()
                Button { AppControls.shared.about() } label: {
                    Text(l("About", "О программе") + " v" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10).padding(.vertical, 9).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(.secondary)
            }.padding(.horizontal, 8).padding(.vertical, 12).frame(width: 200).frame(maxHeight: .infinity)
                .background(sidebarColor)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch navigationState.selection {
                    case "general": general
                    case "indicator": indicatorPage
                    case "layout": layoutPage
                    case "dictionary": dictionary
                    case "models": modelPage
                    default: dictationPage
                    }
                }.padding(.horizontal, 12).padding(.vertical, 16).frame(maxWidth: .infinity, alignment: .leading)
            }.background(pageColor)
        }.frame(minWidth: 760, minHeight: 568)
    }
    private func navigation(_ id: String, _ symbol: String, _ title: String) -> some View {
        Button { navigationState.selection = id } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 16)).frame(width: 18)
                Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 9)
                .foregroundStyle(navigationState.selection == id && controlActiveState != .inactive ? Color.white : Color.primary)
                .background(navigationState.selection == id ? (controlActiveState == .inactive ? Color.primary.opacity(0.09) : Color.accentColor) : .clear, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func heading(_ title: String, _ subtitle: String = "") -> some View {
        Text(title).font(.system(size: 14, weight: .semibold)).padding(.horizontal, 16).padding(.bottom, 2)
    }
    private func sectionHeading(_ title: String) -> some View {
        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary).padding(.horizontal, 16)
    }
    private func choice(_ selection: Binding<String>, options: [(String, String)], title: String) -> some View {
        SettingsChoice(selection: selection, options: options, title: title, dark: colorScheme == .dark)
            .frame(width: 215, height: 26)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content).padding(.horizontal, 16).frame(maxWidth: .infinity, alignment: .leading)
            .background(cardColor, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.1), lineWidth: 1))
    }
    private func row<Content: View>(_ title: String, subtitle: String? = nil, status: Bool? = nil, @ViewBuilder control: () -> Content) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13))
                if let subtitle {
                    HStack(spacing: 4) {
                        if let status { Image(systemName: status ? "checkmark.circle.fill" : "exclamationmark.triangle.fill") }
                        Text(subtitle).fixedSize(horizontal: false, vertical: true)
                    }.font(.system(size: 11)).foregroundStyle(status.map { $0 ? Color.green : Color.orange } ?? Color.secondary)
                }
            }
            Spacer(minLength: 12); control()
        }.padding(.vertical, 10)
    }
    private var microphoneOptions: [(String, String)] {
        var options = [("system", l("System default", "Системный по умолчанию"))] + microphones.devices.map { ($0.uid, $0.name) }
        if !options.contains(where: { $0.0 == selectedMicrophone }) {
            options.append((selectedMicrophone, l("Unavailable microphone", "Микрофон недоступен")))
        }
        return options
    }
    private var dictationPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading(l("Dictation", "Диктовка"), l("Speak naturally. Get clear, polished text — locally.", "Говорите свободно. Получайте аккуратный текст — локально."))
            card {
                row(l("Enable dictation", "Включить диктовку")) { Toggle(l("Enable dictation", "Включить диктовку"), isOn: $enabled).labelsHidden().toggleStyle(SettingsSwitchStyle()) }
                Divider()
                row(l("Microphone", "Микрофон"), subtitle: selectedMicrophone == "system" ? (microphones.devices.first(where: { $0.id == microphones.systemDevice })?.name ?? l("Uses your system input device", "Используется системное устройство ввода")) : l("Used only by CMD En-Ru", "Используется только в CMD En-Ru")) {
                    choice($selectedMicrophone, options: microphoneOptions, title: l("Microphone", "Микрофон")).disabled(dictation.busy)
                }
                Divider()
                row(l("Language", "Язык речи"), subtitle: l("Independent of your keyboard layout", "Не зависит от раскладки клавиатуры")) {
                    choice($speechLanguage, options: [("auto", l("Detect automatically", "Определять автоматически")), ("ru", "Русский"), ("en", "English")], title: l("Speech language", "Язык речи"))
                }
                Divider()
                row(l("Correct text", "Исправлять текст"), subtitle: l("Spelling, grammar and punctuation", "Орфография, грамматика и пунктуация")) {
                    Toggle(l("Correct text", "Исправлять текст"), isOn: Binding(get: { !disableCorrection }, set: { disableCorrection = !$0 })).labelsHidden().toggleStyle(SettingsSwitchStyle())
                }
                Divider()
                row(l("Omit period for one sentence", "Убирать точку в одном предложении"), subtitle: l("Keep punctuation for multiple sentences, questions and ellipses", "Сохранять пунктуацию нескольких предложений, вопросов и многоточие")) {
                    Toggle(l("Omit period for one sentence", "Убирать точку в одном предложении"), isOn: $omitSingleSentencePeriod).labelsHidden().toggleStyle(SettingsSwitchStyle())
                }
                Divider()
                row(l("Lowercase short phrases", "Короткие фразы со строчной буквы"), subtitle: l("1–2 words, no final period. Dictionary names keep their case; ? and ! remain.", "1–2 слова, без точки. Имена из словаря сохраняют регистр, ? и ! остаются.")) {
                    Toggle(l("Lowercase short phrases", "Короткие фразы со строчной буквы"), isOn: $lowercaseShortDictation).labelsHidden().toggleStyle(SettingsSwitchStyle())
                }
                Divider()
                row(l("Chat mode", "Режим чата"), subtitle: l("Lowercase start, no final period. Auto: Telegram.", "Строчная буква, без точки в конце. Авто: Telegram.")) {
                    choice($chatMode, options: [("auto", l("Automatic", "Автоматически")), ("on", l("Always", "Всегда")), ("off", l("Off", "Выключен"))], title: l("Chat mode", "Режим чата"))
                }
                Divider()
                row(l("Floating bar", "Плавающая панель")) {
                    Toggle(l("Floating bar", "Плавающая панель"), isOn: Binding(get: { !hideBar }, set: { hideBar = !$0 })).labelsHidden().toggleStyle(SettingsSwitchStyle())
                }
            }
            sectionHeading(l("Keyboard shortcuts", "Сочетания клавиш"))
            card {
                row(l("Hold to talk", "Удерживать и говорить")) { key("Fn") }; Divider()
                row(l("Hands-free recording", "Запись без удержания")) { key("Fn Space") }; Divider()
                row(l("Paste last transcript", "Вставить последний текст")) { key("⌃ ⌘ V") }; Divider()
                row(l("Cancel", "Отменить")) { key("Esc") }
            }
            Text(l("Set Keyboard → Press 🌐 key to → Do Nothing to avoid the system Fn action. Microphone access is requested on first recording.", "Чтобы Fn не вызывал системное действие: System Settings → Keyboard → Press 🌐 key to → Do Nothing. Доступ к микрофону запрашивается при первой записи."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 16)
            if dictation.inputHookFault {
                Label(l("Keyboard hook disabled for safety. Restart CMD En-Ru.", "Перехват клавиш отключён для безопасности. Перезапустите CMD En-Ru."), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange).padding(.horizontal, 16)
            } else if !dictation.accessibilityGranted || !dictation.inputGranted {
                Label(l("Enable Input Monitoring and Accessibility in System Settings for global shortcuts and insertion.", "Для глобальных сочетаний и вставки включите Input Monitoring и Accessibility в System Settings."), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange).padding(.horizontal, 16)
            } else if !dictation.keysAvailable {
                Text(l("Preparing global shortcuts…", "Подготовка глобальных сочетаний…")).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 16)
            }
            if !models.ready {
                Button(l("Download models · ", "Загрузить модели · ") + models.size) { navigationState.selection = "models" }
                    .buttonStyle(.borderedProminent)
            }
            HStack {
                Button(dictation.phase == .recording ? l("Stop recording", "Остановить запись") : l("Test dictation", "Проверить диктовку")) { dictation.toggle() }
                    .disabled(!enabled || !models.ready || (dictation.busy && dictation.phase != .recording))
                if dictation.busy { Button(l("Cancel", "Отмена")) { dictation.cancel() } }
                Text(dictation.status).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }
    private func key(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .medium, design: .monospaced)).padding(.horizontal, 9).padding(.vertical, 4)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
    }
    private var dictionary: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading(l("Dictation dictionary", "Словарь диктовки"))
            Text(l("Add names, brands and terms with their preferred spelling, one per line. The dictation proofreader uses these hints when ‘Correct text’ is enabled.", "Добавьте имена, названия и термины в нужном написании — по одному в строке. Корректор диктовки использует эти подсказки, когда включено «Исправлять текст»."))
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 16)
            TextEditor(text: $vocabulary).font(.system(size: 13)).scrollContentBackground(.hidden)
                .padding(11).frame(height: 180)
                .background(cardColor, in: RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .topLeading) {
                    if vocabulary.isEmpty {
                        Text(l("Example:\nDima Arkatov\nCMD En-Ru\nWhisper", "Пример:\nДима Аркатов\nCMD En-Ru\nWhisper"))
                            .font(.system(size: 13)).foregroundStyle(.tertiary).padding(.horizontal, 16).padding(.vertical, 18).allowsHitTesting(false)
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.1)))
                .accessibilityLabel(l("Preferred spellings, one per line", "Нужное написание, по одному в строке"))
                .onChange(of: vocabulary) { _, value in if value.count > 2000 { vocabulary = String(value.prefix(2000)) } }
            card {
                Text(l("For example, add ‘CMD En-Ru’, then dictate a sentence mentioning it. This helps the proofreader choose that spelling. These are hints, not automatic replacements. The list is saved automatically on this Mac and is not used for keyboard layout correction.", "Например, добавьте «CMD En-Ru», затем продиктуйте предложение с этим названием. Это поможет корректору выбрать такое написание. Список служит подсказкой, а не правилом автозамены. Он сохраняется автоматически на этом Mac и не используется для исправления раскладки."))
                    .font(.system(size: 11)).foregroundStyle(.secondary).padding(.vertical, 12).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private var modelPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading(l("Models", "Модели"), l("Download once. Dictate offline afterwards.", "Одна загрузка. Затем диктовка работает без интернета."))
            card {
                modelRow(.speech)
                Divider()
                modelRow(.editor)
            }
            if models.downloading {
                ProgressView(value: models.progress)
                HStack { Text("\(Int(models.progress * 100))% · " + models.size).monospacedDigit(); Spacer(); Button(l("Cancel", "Отменить")) { models.cancel() } }
            } else if models.ready {
                Label(l("Ready · SHA-256 verified", "Готово · SHA-256 проверены"), systemImage: "checkmark.seal.fill").foregroundStyle(.green).padding(.horizontal, 16)
            } else {
                Button(l("Download · ", "Загрузить · ") + models.size) { models.download() }.buttonStyle(.borderedProminent)
            }
            if !models.error.isEmpty { Text(models.error).font(.caption).foregroundStyle(.red).textSelection(.enabled) }
            Text(l("Audio and transcripts are not uploaded. No account or API key. Models load when needed; the first recognition may take longer.", "Аудио и текст никуда не отправляются. Без аккаунта и API-ключа. Модели загружаются по необходимости; первое распознавание может занять больше времени."))
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 16)
            Button { navigationState.showLicenses = true } label: {
                Label(l("Model and library licenses", "Лицензии моделей и библиотек"), systemImage: "info.circle")
                    .font(.system(size: 12)).contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundStyle(.secondary).padding(.horizontal, 16)
        }.popover(item: $navigationState.modelInfo) { kind in modelDetails(kind) }
            .sheet(isPresented: $navigationState.showLicenses) { licensesSheet }
    }
    private var licensesSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(l("Licenses", "Лицензии")).font(.headline)
            ScrollView {
                Text((Bundle.main.url(forResource: "ThirdPartyNotices", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) }) ?? l("Licenses unavailable", "Лицензии недоступны"))
                    .font(.system(size: 11, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack { Spacer(); Button(l("Close", "Закрыть")) { navigationState.showLicenses = false }.keyboardShortcut(.cancelAction) }
        }.padding(24).frame(width: 560, height: 440)
    }
    private func modelStatus(_ kind: ModelKind) -> (String, Color) {
        if case .failed = models.activity(for: kind) { return (l("Error", "Ошибка"), .red) }
        guard models.ready else { return (l("Download required", "Нужна загрузка"), .secondary) }
        switch models.activity(for: kind) {
        case .unloaded: return (l("Downloaded", "Загружена на диск"), .green)
        case .loading: return (l("Loading…", "Загрузка в память…"), .blue)
        case .ready: return (l("Ready", "Готова к работе"), .green)
        case .processing: return (kind == .speech ? l("Recognizing…", "Распознаёт…") : l("Correcting…", "Исправляет…"), .blue)
        case .failed: return (l("Error", "Ошибка"), .red)
        }
    }
    private func modelRow(_ kind: ModelKind) -> some View {
        let status = modelStatus(kind)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(kind == .speech ? "Whisper Large v3 Turbo" : "Qwen3 4B Instruct").font(.system(size: 13))
                HStack(spacing: 6) {
                    Text(status.0).foregroundStyle(status.1)
                    Text("· " + l("On disk: ", "На диске: ") + models.diskSize(for: kind)).foregroundStyle(.secondary)
                }.font(.system(size: 11))
            }
            Spacer()
            Button { navigationState.modelInfo = kind } label: {
                Image(systemName: "info.circle").font(.system(size: 17)).foregroundStyle(.secondary)
                    .frame(width: 28, height: 28).contentShape(Rectangle())
            }.buttonStyle(.plain).help(l("Model information", "Информация о модели"))
                .accessibilityLabel(kind == .speech ? l("Whisper information", "О модели Whisper") : l("Qwen information", "О модели Qwen"))
        }.padding(.vertical, 10)
    }
    private func modelDetails(_ kind: ModelKind) -> some View {
        let url = URL(string: kind == .speech ? "https://huggingface.co/argmaxinc/whisperkit-coreml" : "https://huggingface.co/Qwen/Qwen3-4B-Instruct-2507")!
        return VStack(alignment: .leading, spacing: 12) {
            Text(kind == .speech ? "Whisper Large v3 Turbo" : "Qwen3 4B Instruct").font(.headline)
            Text(kind == .speech ? l("On-device multilingual speech recognition. Core ML · MIT.", "Локальное распознавание речи на разных языках. Core ML · MIT.") : l("Local spelling, grammar and punctuation correction. Q4_K_M · Apache 2.0.", "Локальное исправление орфографии, грамматики и пунктуации. Q4_K_M · Apache 2.0."))
                .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Text(modelStatus(kind).0).font(.system(size: 12)).foregroundStyle(modelStatus(kind).1)
            if case .failed(let message) = models.activity(for: kind) { Text(message).font(.caption).foregroundStyle(.red).textSelection(.enabled) }
            Button(l("Open model page ↗", "Открыть страницу модели ↗")) { NSWorkspace.shared.open(url) }.buttonStyle(.link)
        }.padding(20).frame(width: 340)
    }
    private var general: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading(l("General", "Основные"))
            card {
                row(l("Interface language", "Язык интерфейса")) {
                    choice($interfaceLanguage, options: [("en", "English"), ("ru", "Русский")], title: l("Interface language", "Язык интерфейса"))
                        .onChange(of: interfaceLanguage) { _, _ in AppControls.shared.refreshLanguage() }
                }
            }
            card {
                row(l("Command keys", "Клавиши Command"), subtitle: l("Left: English · Right: Russian", "Левый: английский · Правый: русский")) { Image(systemName: "command") }
            }
            sectionHeading(l("Permissions", "Разрешения"))
            card {
                row("Input Monitoring", subtitle: l(dictation.inputGranted ? "Granted" : "Required", dictation.inputGranted ? "Разрешено" : "Требуется"), status: dictation.inputGranted) { permissionButton("Privacy_ListenEvent") }; Divider()
                row("Accessibility", subtitle: l(dictation.accessibilityGranted ? "Granted" : "Required", dictation.accessibilityGranted ? "Разрешено" : "Требуется"), status: dictation.accessibilityGranted) { permissionButton("Privacy_Accessibility") }; Divider()
                row("Microphone", subtitle: l(dictation.microphoneGranted ? "Granted" : "Required", dictation.microphoneGranted ? "Разрешено" : "Требуется"), status: dictation.microphoneGranted) { permissionButton("Privacy_Microphone") }
            }
        }
    }
    private var indicatorPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading(l("Indicator", "Индикатор"))
            card {
                row(l("Show language dot", "Показывать точку языка")) {
                    Toggle(l("Show language dot", "Показывать точку языка"), isOn: Binding(get: { !hideDot }, set: { hideDot = !$0 })).labelsHidden().toggleStyle(SettingsSwitchStyle())
                }
                Divider()
                HStack(spacing: 32) {
                    VStack(alignment: .leading, spacing: 20) {
                        HStack { Text(l("Size", "Размер")); Spacer(); Text("\(Int(dotSize)) pt").monospacedDigit().foregroundStyle(.secondary) }
                        Slider(value: Binding(get: { dotSize }, set: { dotSize = $0.rounded() }), in: 4...28)
                        HStack { Text(l("Vertical position", "Положение по вертикали")); Spacer(); Text(String(format: "%.1f pt", dotOffset)).monospacedDigit().foregroundStyle(.secondary) }
                        Slider(value: $dotOffset, in: -24...8)
                    }
                    HStack(spacing: 30) {
                        dot("DotBlue", "EN"); dot("DotRed", "RU")
                    }.frame(width: 130)
                }.padding(.vertical, 18).disabled(hideDot).opacity(hideDot ? 0.45 : 1)
            }
        }
    }
    private var layoutPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading(l("Layout correction", "Исправление раскладки"))
            card {
                row(l("Automatic EN/RU correction", "Автоисправление EN/RU"), subtitle: l("Correct keyboard layout while typing and Russian spelling after Space. Off by default.", "Исправлять раскладку при наборе и русскую орфографию после пробела. По умолчанию выключено.")) {
                    Toggle(l("Automatic EN/RU correction", "Автоисправление EN/RU"), isOn: $layoutCorrection).labelsHidden().toggleStyle(SettingsSwitchStyle())
                }
                Divider()
                row(l("Convert text", "Преобразовать текст"), subtitle: l("Converts the selection, or all text in the active field when nothing is selected. Click to change the shortcut.", "Преобразует выделение, а без него — весь текст в активном поле. Нажмите, чтобы изменить сочетание.")) {
                    Button { shortcutRecorder.begin() } label: {
                        key(shortcutRecorder.recording ? l("Press keys…", "Нажмите клавиши…") : LayoutShortcut.current.label)
                    }.buttonStyle(.plain).disabled(dictation.busy)
                        .accessibilityLabel(l("Change layout conversion shortcut", "Изменить сочетание для раскладки"))
                        .accessibilityValue(LayoutShortcut.current.label)
                }
                if shortcutRecorder.invalid {
                    Text(l("Use Control, Option or Command with a key. This combination may already be reserved.", "Используйте Control, Option или Command с клавишей. Выбранное сочетание может быть зарезервировано."))
                        .font(.system(size: 11)).foregroundStyle(.orange).padding(.vertical, 8)
                }
            }
            card {
                row(l("Learn from Undo", "Учиться на отменах"), subtitle: l("Undo an unwanted correction with Cmd+Z. The original word becomes a local exception. No text history is stored.", "Отмените нежелательное исправление через Cmd+Z. Исходное слово станет локальным исключением. История текста не сохраняется.")) {
                    Toggle(l("Learn from Undo", "Учиться на отменах"), isOn: $learnCorrections).labelsHidden().toggleStyle(SettingsSwitchStyle())
                }
                Divider()
                row(l("Learned exceptions", "Изученные исключения")) { Text(String(learning.profile.ignored.count)).monospacedDigit().foregroundStyle(.secondary) }
                Divider()
                row(l("Verified corrections", "Подтверждённые исправления")) { Text(String((learning.profile.counts["layout"] ?? 0) + (learning.profile.counts["spelling"] ?? 0))).monospacedDigit().foregroundStyle(.secondary) }
                Divider()
                row(l("Undone corrections", "Отменённые исправления")) { Text(String(learning.profile.counts["undone"] ?? 0)).monospacedDigit().foregroundStyle(.secondary) }
                Divider()
                row(l("Reset learning", "Сбросить обучение")) {
                    Button(l("Reset", "Сбросить")) { learning.reset() }.buttonStyle(.bordered).disabled(learning.profile.ignored.isEmpty && learning.profile.counts.isEmpty)
                }
            }
            card {
                Text(l("Uses macOS dictionaries locally. Password fields, file names, Terminal and code editors are excluded. Correction needs Accessibility and a text field with selection support.", "Использует локальные словари macOS. Пароли, имена файлов, Terminal и редакторы кода исключены. Для исправления нужны Accessibility и поддержка выделения в текстовом поле."))
                    .font(.system(size: 11)).foregroundStyle(.secondary).padding(.vertical, 12)
            }
        }.onDisappear { shortcutRecorder.cancel() }
    }
    private func dot(_ name: String, _ caption: String) -> some View {
        VStack(spacing: 14) {
            Image(nsImage: NSImage(named: name) ?? NSImage()).resizable().frame(width: dotSize, height: dotSize)
            Text(caption).font(.caption).foregroundStyle(.secondary)
        }.frame(width: 40, height: 110)
    }
    private func permissionButton(_ anchor: String) -> some View {
        Button { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?" + anchor)!) } label: {
            Text(l("Open Settings…", "Открыть настройки…")).font(.system(size: 12)).padding(.horizontal, 10).frame(height: 26)
                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6)).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

@MainActor final class DictationPanel {
    private let panel: NSPanel
    private let resultPanel: NSPanel
    init(controller: DictationController) {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 280, height: 62), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false; panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone]; panel.hidesOnDeactivate = false
        panel.contentView = NSHostingView(rootView: RecordingBar(controller: controller))
        resultPanel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 290), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        resultPanel.title = "CMD En-Ru"; resultPanel.isReleasedWhenClosed = false; resultPanel.level = .floating
        resultPanel.contentView = NSHostingView(rootView: DictationResult(controller: controller))
    }
    func updateVisibility(_ visible: Bool) {
        guard visible, let screen = NSScreen.main, !foregroundCovers(screen) else {
            if panel.isVisible { panel.orderOut(nil) }
            return
        }
        let frame = screen.visibleFrame
        let origin = NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.minY + 8)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    // Some video players cover the display without creating a fullscreen Space.
    private func foregroundCovers(_ screen: NSScreen) -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let display = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        let bounds = CGDisplayBounds(display.uint32Value).insetBy(dx: 1, dy: 1)
        return windows.contains { window in
            guard window[kCGWindowOwnerPID as String] as? Int32 == pid,
                  window[kCGWindowLayer as String] as? Int == 0,
                  let dictionary = window[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: dictionary as CFDictionary) else { return false }
            return frame.contains(bounds)
        }
    }
    func dismissResult() { resultPanel.orderOut(nil) }
    func showResult() { resultPanel.center(); resultPanel.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) }
}

private struct RecordingBar: View {
    @ObservedObject var controller: DictationController
    @ObservedObject private var language = UILanguage.shared
    @ObservedObject private var hoverState = SettingsNavigation()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(spacing: 5) {
            if hoverState.hover && !controller.busy {
                Text(language.text("Hold Fn to dictate", "Удерживайте Fn и говорите")).font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 10).padding(.vertical, 5).background(.black.opacity(0.85), in: Capsule())
            }
            HStack(spacing: 9) {
                if controller.busy {
                    if controller.phase == .recording {
                        TimelineView(.animation(minimumInterval: reduceMotion ? 0.2 : 1.0 / 30)) { context in
                            HStack(spacing: 3) {
                                ForEach(0..<9) { i in
                                    let phase = context.date.timeIntervalSinceReferenceDate * 9 + Double(i) * 0.8
                                    let pulse = reduceMotion ? 0.7 : abs(sin(phase))
                                    Capsule().fill(.white).frame(width: 3, height: 3 + CGFloat(controller.level) * 21 * pulse)
                                }
                            }.frame(width: 51, height: 24)
                        }
                        Text(String(format: "%d:%02d", controller.seconds / 60, controller.seconds % 60)).font(.system(size: 11, design: .monospaced))
                        Button { controller.finish() } label: { Image(systemName: "stop.fill").font(.system(size: 9)) }.buttonStyle(.plain).help(language.text("Stop", "Остановить"))
                    } else {
                        ProgressView().controlSize(.mini).tint(.white)
                        Text(controller.status).font(.system(size: 11))
                    }
                } else {
                    Capsule().fill(.white.opacity(0.8)).frame(width: 36, height: 4)
                }
            }.padding(.horizontal, controller.busy ? 14 : 13).frame(height: controller.busy ? 36 : 16)
                .background(.black.opacity(0.87), in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.12), lineWidth: 0.5))
                .onTapGesture { controller.toggle() }
                .accessibilityLabel(controller.status)
                .accessibilityAddTraits(.isButton)
        }.frame(width: 280, height: 62, alignment: .bottom).foregroundStyle(.white)
            .onHover { hoverState.hover = $0 }.animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: controller.phase)
    }
}

private struct DictationResult: View {
    @ObservedObject var controller: DictationController
    @ObservedObject private var language = UILanguage.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(language.text("Dictation", "Диктовка")).font(.headline)
            if !controller.message.isEmpty { Text(controller.message).font(.caption).foregroundStyle(.secondary) }
            if !controller.result.isEmpty {
                ScrollView { Text(controller.result).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                HStack {
                    Text(language.text("Target changed or insertion unavailable", "Поле изменилось или вставка недоступна")).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Button(language.text("Copy", "Копировать")) { controller.copy() }.keyboardShortcut("c", modifiers: [.command])
                }
                if controller.original != controller.result {
                    DisclosureGroup(language.text("Original", "Исходный текст")) { Text(controller.original).font(.caption).textSelection(.enabled) }
                }
            }
        }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct SettingsSwitchStyle: ToggleStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule().fill(configuration.isOn ? Color.accentColor : Color.primary.opacity(0.12))
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule().fill(.white).frame(width: 20, height: 14).padding(1)
                }.frame(width: 36, height: 16).padding(.vertical, 4).contentShape(Rectangle())
        }.buttonStyle(.plain).opacity(enabled ? 1 : 0.45)
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
            }
            .accessibilityValue(configuration.isOn ? UILanguage.shared.text("On", "Включено") : UILanguage.shared.text("Off", "Выключено"))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isOn)
    }
}

private struct SettingsChoice: NSViewRepresentable {
    @Binding var selection: String
    let options: [(String, String)]
    let title: String
    let dark: Bool
    final class Coordinator: NSObject {
        var owner: SettingsChoice
        init(_ owner: SettingsChoice) { self.owner = owner }
        @objc func select(_ sender: NSPopUpButton) {
            guard owner.options.indices.contains(sender.indexOfSelectedItem) else { return }
            owner.selection = owner.options[sender.indexOfSelectedItem].0
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class PopupView: NSView {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        private let arrow = NSImageView()
        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true; layer?.cornerRadius = 6
            button.isBordered = false; button.font = .systemFont(ofSize: 13)
            button.alignment = .left
            (button.cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
            arrow.image = NSImage(systemSymbolName: "chevron.up.chevron.down", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
            arrow.contentTintColor = .secondaryLabelColor
            arrow.setAccessibilityElement(false)
            addSubview(button); addSubview(arrow)
        }
        required init?(coder: NSCoder) { return nil }
        override func layout() {
            super.layout()
            button.frame = NSRect(x: 4, y: 1, width: max(0, bounds.width - 8), height: max(0, bounds.height - 2))
            arrow.frame = NSRect(x: bounds.width - 22, y: (bounds.height - 14) / 2, width: 10, height: 14)
        }
        override func hitTest(_ point: NSPoint) -> NSView? {
            guard bounds.contains(convert(point, from: superview)) else { return nil }
            return button
        }
    }
    func makeNSView(context: Context) -> PopupView {
        let view = PopupView(frame: NSRect(x: 0, y: 0, width: 215, height: 26))
        view.button.target = context.coordinator; view.button.action = #selector(Coordinator.select(_:))
        return view
    }
    func updateNSView(_ view: PopupView, context: Context) {
        context.coordinator.owner = self
        let shade: CGFloat = dark ? 40/255 : 0.94
        view.layer?.backgroundColor = NSColor(srgbRed: shade, green: shade, blue: shade, alpha: 1).cgColor
        let button = view.button
        if button.itemTitles != options.map({ $0.1 }) {
            button.removeAllItems(); button.addItems(withTitles: options.map { $0.1 })
        }
        button.selectItem(at: options.firstIndex(where: { $0.0 == selection }) ?? 0)
        button.setAccessibilityLabel(title)
        button.isEnabled = context.environment.isEnabled
        button.toolTip = options.first(where: { $0.0 == selection })?.1
        view.needsLayout = true
    }
}
