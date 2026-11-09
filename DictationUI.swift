import Cocoa
import SwiftUI
import AVFoundation

private final class SettingsNavigation: ObservableObject {
    @Published var selection: String
    @Published var hover = false
    init(_ selection: String = "dictation") { self.selection = selection }
}

struct SettingsShell: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var language = UILanguage.shared
    @ObservedObject private var dictation = DictationController.shared
    @ObservedObject private var models = SpeechModels.shared
    @ObservedObject private var navigationState: SettingsNavigation
    init(selection: String = "dictation") { navigationState = SettingsNavigation(selection) }
    @AppStorage("layoutCorrection") private var layoutCorrection = false
    @AppStorage("interfaceLanguage") private var interfaceLanguage = "en"
    @AppStorage("hideLanguageDot") private var hideDot = false
    @AppStorage("dictationEnabled") private var enabled = false
    @AppStorage("hideDictationBar") private var hideBar = false
    @AppStorage("disableTextCorrection") private var disableCorrection = false
    @AppStorage("speechLanguage") private var speechLanguage = "auto"
    @AppStorage("chatMode") private var chatMode = "auto"
    @AppStorage("dictationVocabulary") private var vocabulary = ""
    @AppStorage("dotSize") private var dotSize = 14.0
    @AppStorage("dotOffset") private var dotOffset = -14.0
    private var sidebarColor: Color { colorScheme == .dark ? Color(white: 0.255) : Color(white: 0.93) }
    private var pageColor: Color { colorScheme == .dark ? Color(white: 0.118) : Color(white: 0.97) }
    private var cardColor: Color { colorScheme == .dark ? Color(white: 0.071) : .white }
    private func l(_ en: String, _ ru: String) -> String { language.text(en, ru) }
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Color.clear.frame(height: 16)
                navigation("general", "command", l("General", "Основные"))
                navigation("indicator", "circle.fill", l("Indicator", "Индикатор"))
                navigation("layout", "keyboard", l("Layout", "Раскладка"))
                navigation("dictation", "waveform", l("Dictation", "Диктовка"))
                navigation("dictionary", "text.book.closed", l("Dictionary", "Словарь"))
                navigation("models", "internaldrive", l("Models", "Модели"))
                Spacer()
                Button(l("About CMD En-Ru", "О программе")) { AppControls.shared.about() }.buttonStyle(.plain).foregroundStyle(.secondary)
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
            Label(title, systemImage: symbol).font(.system(size: 14, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 9)
                .foregroundStyle(navigationState.selection == id ? Color.white : Color.primary)
                .background(navigationState.selection == id ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain)
    }
    private func heading(_ title: String, _ subtitle: String = "") -> some View {
        Text(title).font(.system(size: 14, weight: .semibold)).padding(.horizontal, 8).padding(.bottom, 2)
    }
    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content).padding(.horizontal, 16)
            .background(cardColor, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.1), lineWidth: 1))
    }
    private func row<Content: View>(_ title: String, subtitle: String? = nil, @ViewBuilder control: () -> Content) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13))
                if let subtitle { Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 12); control()
        }.padding(.vertical, 10)
    }
    private var dictationPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading(l("Dictation", "Диктовка"), l("Speak naturally. Get clear, polished text — locally.", "Говорите свободно. Получайте аккуратный текст — локально."))
            card {
                row(l("Enable dictation", "Включить диктовку")) { Toggle("", isOn: $enabled).labelsHidden().toggleStyle(.switch) }
                Divider()
                row(l("Microphone", "Микрофон"), subtitle: l("Uses your system input device", "Используется системное устройство ввода")) {
                    Text(AVCaptureDevice.default(for: .audio)?.localizedName ?? l("System default", "Системный")).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                }
                Divider()
                row(l("Language", "Язык речи"), subtitle: l("Independent of your keyboard layout", "Не зависит от раскладки клавиатуры")) {
                    Picker("", selection: $speechLanguage) {
                        Text(l("Detect automatically", "Определять автоматически")).tag("auto")
                        Text("Русский").tag("ru"); Text("English").tag("en")
                    }.labelsHidden().frame(width: 215)
                }
                Divider()
                row(l("Correct text", "Исправлять текст"), subtitle: l("Spelling, grammar and punctuation", "Орфография, грамматика и пунктуация")) {
                    Toggle("", isOn: Binding(get: { !disableCorrection }, set: { disableCorrection = !$0 })).labelsHidden().toggleStyle(.switch)
                }
                Divider()
                row(l("Chat mode", "Режим чата"), subtitle: l("Lowercase start, no final period. Auto: Telegram.", "Строчная буква, без точки в конце. Авто: Telegram.")) {
                    Picker("", selection: $chatMode) {
                        Text(l("Automatic", "Автоматически")).tag("auto")
                        Text(l("Always", "Всегда")).tag("on")
                        Text(l("Off", "Выключен")).tag("off")
                    }.labelsHidden().frame(width: 160)
                }
                Divider()
                row(l("Floating bar", "Плавающая панель")) {
                    Toggle("", isOn: Binding(get: { !hideBar }, set: { hideBar = !$0 })).labelsHidden().toggleStyle(.switch)
                }
            }
            Text(l("Keyboard shortcuts", "Сочетания клавиш")).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
            card {
                row(l("Hold to talk", "Удерживать и говорить")) { key("Fn") }; Divider()
                row(l("Hands-free recording", "Запись без удержания")) { key("Fn Space") }; Divider()
                row(l("Paste last transcript", "Вставить последний текст")) { key("⌃ ⌘ V") }; Divider()
                row(l("Cancel", "Отменить")) { key("Esc") }
            }
            Text(l("Set Keyboard → Press 🌐 key to → Do Nothing to avoid the system Fn action. Microphone access is requested on first recording.", "Чтобы Fn не вызывал системное действие: System Settings → Keyboard → Press 🌐 key to → Do Nothing. Доступ к микрофону запрашивается при первой записи."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !dictation.keysAvailable {
                Label(l("Enable Accessibility in System Settings for Fn shortcuts and insertion.", "Для Fn и вставки включите Accessibility в System Settings."), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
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
            heading(l("Dictionary", "Словарь"), l("Names and terms the local editor should preserve. One per line.", "Имена и термины, которые нужно сохранять. По одному в строке."))
            TextEditor(text: $vocabulary).font(.body).padding(10).frame(height: 280)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                .onChange(of: vocabulary) { _, value in if value.count > 2000 { vocabulary = String(value.prefix(2000)) } }
            Text(l("Stored only on this Mac. Used by text correction.", "Хранится только на этом Mac. Используется при исправлении текста."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private var modelPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading(l("Models", "Модели"), l("Download once. Dictate offline afterwards.", "Одна загрузка. Затем диктовка работает без интернета."))
            card {
                row("Whisper Large v3 Turbo", subtitle: l("Speech recognition · multilingual · MIT", "Распознавание речи · разные языки · MIT")) { Image(systemName: "waveform").foregroundStyle(.blue) }
                Divider()
                row("Qwen3 4B Instruct", subtitle: l("Text correction · Q4_K_M · Apache 2.0", "Исправление текста · Q4_K_M · Apache 2.0")) { Image(systemName: "text.badge.checkmark").foregroundStyle(.blue) }
            }
            if models.downloading {
                ProgressView(value: models.progress)
                HStack { Text("\(Int(models.progress * 100))% · " + models.size).monospacedDigit(); Spacer(); Button(l("Cancel", "Отменить")) { models.cancel() } }
            } else if models.ready {
                Label(l("Ready · SHA-256 verified", "Готово · SHA-256 проверены"), systemImage: "checkmark.seal.fill").foregroundStyle(.green)
            } else {
                Button(l("Download · ", "Загрузить · ") + models.size) { models.download() }.buttonStyle(.borderedProminent)
            }
            if !models.error.isEmpty { Text(models.error).font(.caption).foregroundStyle(.red).textSelection(.enabled) }
            Text(l("Audio and transcripts are not uploaded. No account or API key. Models load when needed; the first recognition may take longer.", "Аудио и текст никуда не отправляются. Без аккаунта и API-ключа. Модели загружаются по необходимости; первое распознавание может занять больше времени."))
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Link(l("Model and library licenses", "Лицензии моделей и библиотек"), destination: Bundle.main.url(forResource: "ThirdPartyNotices", withExtension: "txt")!)
        }
    }
    private var general: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading(l("General", "Основные"))
            card {
                row(l("Interface language", "Язык интерфейса")) {
                    Picker("", selection: $interfaceLanguage) {
                        Text("English").tag("en"); Text("Русский").tag("ru")
                    }.labelsHidden().frame(width: 160)
                        .onChange(of: interfaceLanguage) { _, _ in AppControls.shared.refreshLanguage() }
                }
            }
            card {
                row(l("Command keys", "Клавиши Command"), subtitle: l("Left: English · Right: Russian", "Левый: английский · Правый: русский")) { Image(systemName: "command") }
            }
            Text(l("Permissions", "Разрешения")).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
            card {
                row("Input Monitoring", subtitle: l(dictation.inputGranted ? "Granted" : "Required", dictation.inputGranted ? "Разрешено" : "Требуется")) { permissionButton("Privacy_ListenEvent") }; Divider()
                row("Accessibility", subtitle: l(dictation.accessibilityGranted ? "Granted" : "Required", dictation.accessibilityGranted ? "Разрешено" : "Требуется")) { permissionButton("Privacy_Accessibility") }; Divider()
                row("Microphone", subtitle: l(dictation.microphoneGranted ? "Granted" : "Required", dictation.microphoneGranted ? "Разрешено" : "Требуется")) { permissionButton("Privacy_Microphone") }
            }
        }
    }
    private var indicatorPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading(l("Indicator", "Индикатор"))
            card {
                row(l("Show language dot", "Показывать точку языка")) {
                    Toggle("", isOn: Binding(get: { !hideDot }, set: { hideDot = !$0 })).labelsHidden().toggleStyle(.switch)
                }
                Divider()
                HStack(spacing: 32) {
                    VStack(alignment: .leading, spacing: 20) {
                        HStack { Text(l("Size", "Размер")); Spacer(); Text("\(Int(dotSize)) pt").foregroundStyle(.secondary) }
                        Slider(value: Binding(get: { dotSize }, set: { dotSize = $0.rounded() }), in: 4...28)
                        HStack { Text(l("Vertical position", "Положение по вертикали")); Spacer(); Text(String(format: "%.1f pt", dotOffset)).foregroundStyle(.secondary) }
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
                row(l("Automatic EN/RU correction", "Автоисправление EN/RU"), subtitle: l("Correct wrong-layout words while typing. Off by default.", "Исправлять неверную раскладку прямо при наборе. По умолчанию выключено.")) {
                    Toggle("", isOn: $layoutCorrection).labelsHidden().toggleStyle(.switch)
                }
                Divider()
                row(l("Convert selected text", "Преобразовать выделенный текст"), subtitle: l("Select text, then press Control+Option+Space.", "Выделите текст и нажмите Control+Option+Space.")) { Text("⌃⌥Space").font(.system(size: 11, design: .monospaced)) }
            }
            card {
                Text(l("Uses macOS dictionaries locally. Password fields, Terminal and code editors are excluded. Correction needs Accessibility and a text field with selection support.", "Использует локальные словари macOS. Пароли, Terminal и редакторы кода исключены. Для исправления нужны Accessibility и поддержка выделения в текстовом поле."))
                    .font(.system(size: 11)).foregroundStyle(.secondary).padding(.vertical, 12)
            }
        }
    }
    private func dot(_ name: String, _ caption: String) -> some View {
        VStack(spacing: 14) {
            Image(nsImage: NSImage(named: name) ?? NSImage()).resizable().frame(width: dotSize, height: dotSize)
            Text(caption).font(.caption).foregroundStyle(.secondary)
        }.frame(width: 40, height: 110)
    }
    private func permissionButton(_ anchor: String) -> some View {
        Button(l("Open Settings…", "Открыть настройки…")) {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?" + anchor)!)
        }
    }
}

@MainActor final class DictationPanel {
    private let panel: NSPanel
    private let resultPanel: NSPanel
    init(controller: DictationController) {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 280, height: 62), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false; panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; panel.hidesOnDeactivate = false
        panel.contentView = NSHostingView(rootView: RecordingBar(controller: controller))
        resultPanel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 290), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        resultPanel.title = "CMD En-Ru"; resultPanel.isReleasedWhenClosed = false; resultPanel.level = .floating
        resultPanel.contentView = NSHostingView(rootView: DictationResult(controller: controller))
    }
    func updateVisibility(_ visible: Bool) {
        if visible, let screen = NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.midX - 140, y: frame.minY + 8)); panel.orderFrontRegardless()
        } else { panel.orderOut(nil) }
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
