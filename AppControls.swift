import Cocoa
import ApplicationServices
import Carbon

final class AppControls: NSObject, NSMenuDelegate, NSWindowDelegate {
    static let shared = AppControls()
    private var languageObserver: NSObjectProtocol?
    private var russian = false
    private var localizedViews: [() -> Void] = []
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
        "Settings…": "Настройки…", "Check Permissions…": "Проверить разрешения…",
        "About CMD En-Ru": "О программе CMD En-Ru", "Quit CMD En-Ru": "Завершить CMD En-Ru",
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
        let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        let next = languages(source).contains { $0 == "ru" || $0.hasPrefix("ru-") }
        guard next != russian else { return }
        russian = next
        // Update existing controls in place, preserving focus and slider gestures.
        localizedViews.forEach { $0() }
        window?.title = localized("CMD En-Ru Settings")
        sizeSlider?.setAccessibilityLabel(localized("Dot size"))
        offsetSlider?.setAccessibilityLabel(localized("Dot vertical position"))
        updateMenuTitles(); updatePreview(); refresh(); updateAbout()
    }
    private func updateMenuTitles() {
        guard let menu = statusItem?.menu else { return }
        let titles = ["CMD En-Ru · " + localized(paused ? "Paused" : "Active"), "",
                      localized(paused ? "Resume" : "Pause"), localized("Show Language Dot"), localized("Start at Login"), "",
                      localized("Settings…"), localized("Check Permissions…"), localized("About CMD En-Ru"), "", localized("Quit CMD En-Ru")]
        for (item, title) in zip(menu.items, titles) where !item.isSeparatorItem { item.title = title }
    }
    var paused = false
    var indicatorEnabled: Bool { !UserDefaults.standard.bool(forKey: "hideLanguageDot") }
    private var statusItem: NSStatusItem!
    private var window: NSWindow?
    private var permissionLabel: NSTextField?
    private var accessibilityLabel: NSTextField?
    private var offsetSlider: NSSlider?
    private var sizeSlider: NSSlider?
    private var sizeLabel: NSTextField?
    private var offsetLabel: NSTextField?
    private var livePreview: IndicatorPreview?
    var dotSize: Double { min(28, max(4, UserDefaults.standard.object(forKey: "dotSize") as? Double ?? 14)) }
    private var refreshTimer: Timer?
    private var closeShortcut: Any?
    var retryTap: (() -> Void)?
    var offset: Double { UserDefaults.standard.object(forKey: "dotOffset") as? Double ?? -14 }

    func start() {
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
        languageObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main
        ) { [weak self] _ in self?.refreshLanguage() }
        closeShortcut = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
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
        menu.addItem(item("Check Permissions…", #selector(showSettings)))
        menu.addItem(item("About CMD En-Ru", #selector(about)))
        menu.addItem(.separator()); menu.addItem(item("Quit CMD En-Ru", #selector(quit)))
        updateMenuTitles()
    }
    @objc private func togglePause() { paused.toggle(); rebuildMenu() }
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
    @objc func showSettings() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 580), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = localized("CMD En-Ru Settings"); w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true
            w.standardWindowButton(.miniaturizeButton)?.isHidden = true
            w.standardWindowButton(.zoomButton)?.isHidden = true
            w.isReleasedWhenClosed = false; w.delegate = self; w.isMovableByWindowBackground = true
            guard let root = w.contentView else { return }
            func text(_ value: String, _ frame: NSRect, size: CGFloat = 13, weight: NSFont.Weight = .regular, secondary: Bool = false) -> NSTextField {
                let l = NSTextField(labelWithString: localized(value)); l.frame = frame
                localizedViews.append { [weak self, weak l] in l?.stringValue = self?.localized(value) ?? value }
                l.font = .systemFont(ofSize: size, weight: weight); l.textColor = secondary ? .secondaryLabelColor : .labelColor
                root.addSubview(l); return l
            }
            let icon = NSImageView(frame: NSRect(x: 278, y: 474, width: 64, height: 64))
            icon.image = bundledIcon
            icon.imageScaling = .scaleProportionallyUpOrDown
            icon.setAccessibilityLabel("CMD En-Ru")
            root.addSubview(icon)
            let subtitle = text("A little clarity, in every keystroke", NSRect(x: 28, y: 450, width: 564, height: 24), secondary: true)
            subtitle.alignment = .center
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
            let versionLabel = text("v" + version, NSRect(x: 500, y: 19, width: 90, height: 20), size: 11, secondary: true)
            versionLabel.alignment = .right
            _ = text("Language indicator", NSRect(x: 30, y: 426, width: 450, height: 24), size: 15, weight: .semibold)
            let card = SettingsCard(frame: NSRect(x: 24, y: 196, width: 572, height: 220)); root.addSubview(card)
            _ = text("Size", NSRect(x: 44, y: 367, width: 160, height: 24), weight: .medium)
            sizeLabel = text("", NSRect(x: 282, y: 367, width: 100, height: 24), secondary: true)
            sizeLabel?.alignment = .right; sizeLabel?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
            let diameter = NSSlider(value: dotSize, minValue: 4, maxValue: 28, target: self, action: #selector(sizeChanged))
            diameter.frame = NSRect(x: 44, y: 335, width: 338, height: 24); diameter.isContinuous = true
            diameter.setAccessibilityLabel(localized("Dot size")); root.addSubview(diameter); sizeSlider = diameter
            _ = text("Vertical position", NSRect(x: 44, y: 290, width: 200, height: 24), weight: .medium)
            offsetLabel = text("", NSRect(x: 282, y: 290, width: 100, height: 24), secondary: true)
            offsetLabel?.alignment = .right; offsetLabel?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
            let slider = NSSlider(value: offset, minValue: -24, maxValue: 8, target: self, action: #selector(offsetChanged))
            slider.frame = NSRect(x: 44, y: 258, width: 338, height: 24); slider.isContinuous = true
            slider.setAccessibilityLabel(localized("Dot vertical position")); root.addSubview(slider); offsetSlider = slider
            let preview = IndicatorPreview(frame: NSRect(x: 408, y: 212, width: 172, height: 188)); root.addSubview(preview); livePreview = preview
            _ = text("Permissions", NSRect(x: 30, y: 153, width: 300, height: 24), size: 15, weight: .semibold)
            root.addSubview(SettingsCard(frame: NSRect(x: 24, y: 56, width: 572, height: 88)))
            permissionLabel = text("", NSRect(x: 44, y: 108, width: 310, height: 22))
            accessibilityLabel = text("", NSRect(x: 44, y: 71, width: 310, height: 22))
            func button(_ title: String, _ frame: NSRect, _ action: Selector) {
                let b = NSButton(title: localized(title), target: self, action: action); b.frame = frame; b.bezelStyle = .rounded; b.font = .systemFont(ofSize: 12); root.addSubview(b)
                localizedViews.append { [weak self, weak b] in b?.title = self?.localized(title) ?? title }
            }
            button("Input Monitoring…", NSRect(x: 362, y: 105, width: 212, height: 28), #selector(inputPermission))
            button("Accessibility…", NSRect(x: 362, y: 68, width: 212, height: 28), #selector(accessibilityPermission))
            _ = text("Changes saved automatically", NSRect(x: 30, y: 19, width: 290, height: 20), size: 11, secondary: true)
            window = w
        }
        updatePreview(); refresh(); window?.center(); window?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
    }
    @objc private func refresh() {
        let input = CGPreflightListenEventAccess(), ax = AXIsProcessTrusted()
        permissionLabel?.stringValue = localized("Input Monitoring") + " · " + localized(input ? "Granted" : "Required")
        accessibilityLabel?.stringValue = localized("Accessibility") + " · " + localized(ax ? "Granted" : "Required")
        if input { retryTap?() }
    }
    @objc private func inputPermission() {
        _ = CGRequestListenEventAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }
    @objc private func accessibilityPermission() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc private func offsetChanged() {
        if let slider = offsetSlider { UserDefaults.standard.set(slider.doubleValue, forKey: "dotOffset") }
        updatePreview()
    }
    @objc private func sizeChanged() {
        if let slider = sizeSlider {
            let size = slider.doubleValue.rounded()
            slider.doubleValue = size; UserDefaults.standard.set(size, forKey: "dotSize")
        }
        updatePreview()
    }
    private func updatePreview() {
        let size = dotSize
        sizeLabel?.stringValue = "\(Int(size)) pt"
        offsetLabel?.stringValue = String(format: "%.1f pt", offset)
        livePreview?.size = size
        livePreview?.needsDisplay = true
    }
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

private class SettingsCard: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 14, yRadius: 14)
        NSColor.controlBackgroundColor.setFill(); path.fill()
        NSColor.separatorColor.withAlphaComponent(0.35).setStroke(); path.lineWidth = 0.5; path.stroke()
    }
}
private final class IndicatorPreview: NSView {
    var size = 14.0
    private let blue = NSImage(named: "DotBlue")
    private let red = NSImage(named: "DotRed")
    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10).fill()
        let caption: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 10, weight: .medium), .foregroundColor: NSColor.secondaryLabelColor]
        for (x, image, language) in [(50.0, blue, "EN"), (122.0, red, "RU")] {
            image?.draw(in: NSRect(x: x - size / 2, y: bounds.midY - size / 2, width: size, height: size))
            let text = language as NSString
            text.draw(at: NSPoint(x: x - text.size(withAttributes: caption).width / 2, y: bounds.midY - size / 2 - 28), withAttributes: caption)
        }
    }
}
