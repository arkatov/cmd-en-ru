import Cocoa
import SwiftUI
import ApplicationServices
import Carbon

final class AppControls: NSObject, NSMenuDelegate, NSWindowDelegate {
    static let shared = AppControls()
    private var languageObserver: NSObjectProtocol?
    private var russian = false
    private var aboutAlert: NSAlert?
    // Load only from this running bundle; avoid Launch Services resolving another copy on Desktop.
    private lazy var bundledIcon: NSImage = {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let image = NSImage(contentsOf: url) { return image }
        return NSImage(systemSymbolName: "command", accessibilityDescription: "CMD En-Ru") ?? NSImage(size: NSSize(width: 64, height: 64))
    }()
    private static let translations = [
        "Paused": "Приостановлено", "Active": "Активно", "Resume": "Продолжить", "Pause": "Приостановить",
        "Show Language Dot": "Показывать точку языка", "Start at Login": "Запускать при входе",
        "Dictation…": "Диктовка…", "Settings…": "Настройки…", "Check Permissions…": "Проверить разрешения…",
        "About": "О программе", "Quit CMD En-Ru": "Завершить CMD En-Ru",
        "CMD En-Ru Settings": "Настройки CMD En-Ru",
        "A little clarity, in every keystroke": "Немного ясности в каждом нажатии",
        "Language indicator": "Индикатор языка", "Size": "Размер", "Vertical position": "Положение по вертикали",
        "Lower": "Ниже", "Higher": "Выше", "Permissions": "Разрешения",
        "Input Monitoring": "Мониторинг ввода", "Accessibility": "Универсальный доступ",
        "Input Monitoring…": "Мониторинг ввода…", "Accessibility…": "Универсальный доступ…",
        "Granted": "Разрешено", "Required": "Требуется", "Changes saved automatically": "Изменения сохраняются автоматически",
        "Dot size": "Размер точки", "Dot vertical position": "Положение точки по вертикали",
        "ACTUAL SIZE": "РЕАЛЬНЫЙ РАЗМЕР", "Contact author": "Написать автору", "Close": "Закрыть"
    ]
    func localized(_ text: String) -> String { russian ? Self.translations[text] ?? text : text }
    func refreshLanguage() {
        let next = UserDefaults.standard.string(forKey: "interfaceLanguage") == "ru"
        MainActor.assumeIsolated { UILanguage.shared.russian = next }
        guard next != russian else { return }
        russian = next
        window?.title = localized("CMD En-Ru Settings")
        updateMenuTitles(); refresh(); updateAbout()
    }
    private func updateMenuTitles() {
        guard let menu = statusItem?.menu else { return }
        let titles = ["CMD En-Ru · " + localized(paused ? "Paused" : "Active"), "",
                      localized(paused ? "Resume" : "Pause"), localized("Show Language Dot"), localized("Start at Login"), "",
                      localized("Settings…"), localized("Dictation…"), localized("Check Permissions…"), localized("About"), "", localized("Quit CMD En-Ru")]
        for (item, title) in zip(menu.items, titles) where !item.isSeparatorItem { item.title = title }
    }
    var paused = false
    var indicatorEnabled: Bool { !UserDefaults.standard.bool(forKey: "hideLanguageDot") }
    private var statusItem: NSStatusItem!
    private var window: NSWindow?
    var dotSize: Double { min(28, max(4, UserDefaults.standard.object(forKey: "dotSize") as? Double ?? 14)) }
    private var refreshTimer: Timer?
    private var closeShortcut: Any?
    var retryTap: (() -> Void)?
    var offset: Double { UserDefaults.standard.object(forKey: "dotOffset") as? Double ?? -14 }

    func start() {
        UserDefaults.standard.register(defaults: ["interfaceLanguage": "en", "dictationVocabulary": DictationVocabulary.examples])
        NSApp.applicationIconImage = bundledIcon
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png"), let image = NSImage(contentsOf: url) {
            image.size = NSSize(width: 13, height: 13); image.isTemplate = true
            statusItem.button?.image = image
        } else { statusItem.button?.title = "⌘" }
        statusItem.button?.toolTip = "CMD En-Ru"
        let menu = NSMenu(); menu.delegate = self; statusItem.menu = menu
        rebuildMenu()
        refreshLanguage()
        languageObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refreshLanguage() }
        closeShortcut = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53, event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty, MainActor.assumeIsolated({ DictationController.shared.busy }) {
                MainActor.assumeIsolated { DictationController.shared.cancel() }; return nil
            }
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
               event.charactersIgnoringModifiers == "w", self?.window?.isKeyWindow == true {
                self?.window?.performClose(nil); return nil
            }
            return event
        }
    }
    func menuWillOpen(_ menu: NSMenu) { rebuildMenu() }
    private func item(_ title: String, _ action: Selector, checked: Bool? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: ""); i.target = self
        if let checked = checked { i.state = checked ? .on : .off }; return i
    }
    private func rebuildMenu() {
        guard let menu = statusItem.menu else { return }; menu.removeAllItems()
        let heading = NSMenuItem(title: "CMD En-Ru · " + (paused ? "Paused" : "Active"), action: nil, keyEquivalent: "")
        menu.addItem(heading); menu.addItem(.separator())
        menu.addItem(item(paused ? "Resume" : "Pause", #selector(togglePause)))
        menu.addItem(item("Show Language Dot", #selector(toggleDot), checked: indicatorEnabled))
        menu.addItem(item("Start at Login", #selector(toggleLogin), checked: loginEnabled))
        menu.addItem(.separator()); menu.addItem(item("Settings…", #selector(showSettings)))
        menu.addItem(item("Dictation…", #selector(showDictation)))
        menu.addItem(item("Check Permissions…", #selector(showSettings)))
        menu.addItem(item("About", #selector(about)))
        menu.addItem(.separator()); menu.addItem(item("Quit CMD En-Ru", #selector(quit)))
        updateMenuTitles()
    }
    @objc private func togglePause() { paused.toggle(); if paused { MainActor.assumeIsolated { DictationController.shared.cancel() } }; rebuildMenu() }
    @objc private func toggleDot() { UserDefaults.standard.set(indicatorEnabled, forKey: "hideLanguageDot"); rebuildMenu() }
    private var loginURL: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/local.cmdlayout.login.plist") }
    private var loginEnabled: Bool { FileManager.default.fileExists(atPath: loginURL.path) }
    @objc private func toggleLogin() {
        do {
            let task = Process(); task.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            task.arguments = ["bootout", "gui/\(getuid())/local.cmdlayout.login"]
            task.standardError = FileHandle.nullDevice; try? task.run(); task.waitUntilExit()
            if loginEnabled { try FileManager.default.removeItem(at: loginURL) }
            else {
                try FileManager.default.createDirectory(at: loginURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                let plist: [String: Any] = ["Label": "local.cmdlayout.login", "ProgramArguments": ["/usr/bin/open", "-a", "/Applications/CMD En-Ru.app"], "RunAtLoad": true]
                try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: loginURL, options: .atomic)
            }
        } catch { alert(error.localizedDescription) }
        rebuildMenu()
    }
    @objc func showSettings() { showPage("general") }
    @objc func showDictation() { showPage("dictation") }
    private func showPage(_ page: String) {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 660), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            w.title = localized("CMD En-Ru Settings"); w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true
            w.standardWindowButton(.miniaturizeButton)?.isHidden = true
            w.standardWindowButton(.zoomButton)?.isHidden = true
            w.isReleasedWhenClosed = false; w.delegate = self
            w.minSize = NSSize(width: 760, height: 600); window = w
        }
        window?.contentView = NSHostingView(rootView: SettingsShell(selection: page))
        window?.center(); window?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh(); MainActor.assumeIsolated { DictationKeys.shared.start() } }
    }
    @objc private func refresh() { if CGPreflightListenEventAccess() { retryTap?() } }
    func windowWillClose(_ notification: Notification) { refreshTimer?.invalidate() }
    private func updateAbout() {
        guard let a = aboutAlert else { return }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let details = russian
            ? "Левый Command: английский\nПравый Command: русский\nТочка языка: синяя EN / красная RU\n\nАвтор: Дима Аркатов"
            : "Left Command: English\nRight Command: Russian\nLanguage dot: blue EN / red RU\n\nAuthor: Dima Arkatov"
        a.informativeText = "v" + version + "\n\n" + details
        a.buttons.first?.title = localized("Close")
    }
    @objc func about() {
        let a = NSAlert(); a.icon = bundledIcon; a.messageText = "CMD En-Ru"
        a.addButton(withTitle: localized("Close"))
        let email = NSButton(title: "dima@arkatov.com", target: self, action: #selector(contactAuthor))
        email.bezelStyle = .inline; email.contentTintColor = .linkColor
        email.frame = NSRect(x: 0, y: 0, width: 260, height: 28)
        a.accessoryView = email; aboutAlert = a; updateAbout()
        NSApp.activate(ignoringOtherApps: true); a.runModal(); aboutAlert = nil
    }
    @objc private func contactAuthor() {
        NSWorkspace.shared.open(URL(string: "mailto:dima@arkatov.com")!)
    }
    private func alert(_ message: String) { let a = NSAlert(); a.icon = bundledIcon; a.messageText = "CMD En-Ru"; a.informativeText = message; NSApp.activate(ignoringOtherApps: true); a.runModal() }
    @objc private func quit() { NSApp.terminate(nil) }
}
