import Cocoa
import Carbon

// Runs before input monitoring or Accessibility setup, only from a read-only volume.
enum DMGInstall {
    static var shouldOffer: Bool {
        let source = Bundle.main.bundleURL.resolvingSymlinksInPath()
        return source.path.hasPrefix("/Volumes/") && (try? source.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) == true
    }
    static func offerIfNeeded() -> Bool {
        guard shouldOffer else { return false }
        let source = Bundle.main.bundleURL.resolvingSymlinksInPath()
        let destination = URL(fileURLWithPath: "/Applications/CMD En-Ru.app")
        let ru = languages(TISCopyCurrentKeyboardInputSource().takeRetainedValue()).contains("ru")
        func localized(_ en: String, _ rus: String) -> String { ru ? rus : en }
        func dialog(_ message: String, _ details: String) -> NSAlert {
            let alert = NSAlert(); alert.messageText = message; alert.informativeText = details
            if let icon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns") { alert.icon = NSImage(contentsOf: icon) }
            return alert
        }
        let installed = FileManager.default.fileExists(atPath: destination.path)
        let question = dialog(localized(installed ? "Update CMD En-Ru?" : "Install CMD En-Ru?", installed ? "Обновить CMD En-Ru?" : "Установить CMD En-Ru?"), localized("The installed app will close, be replaced, and reopen. Your settings will be kept.", "Установленная программа закроется, обновится и запустится снова. Настройки сохранятся."))
        question.addButton(withTitle: localized(installed ? "Update" : "Install", installed ? "Обновить" : "Установить"))
        question.addButton(withTitle: localized("Cancel", "Отмена"))
        NSApp.activate(ignoringOtherApps: true)
        guard question.runModal() == .alertFirstButtonReturn else { return true }
        do {
            try install(source: source, destination: destination)
        } catch {
            let failure = dialog(localized("Installation failed", "Не удалось установить"), localized("The app could not be updated. Check write access to Applications and try again.\n\n", "Не удалось обновить приложение. Проверьте доступ на запись в Applications и повторите попытку.\n\n") + error.localizedDescription)
            failure.addButton(withTitle: "OK"); failure.runModal()
        }
        return true
    }

    private static func run(_ executable: String, _ arguments: [String]) throws {
        let task = Process(); task.executableURL = URL(fileURLWithPath: executable); task.arguments = arguments
        let errors = Pipe(); task.standardError = errors; task.standardOutput = FileHandle.nullDevice
        try task.run()
        let data = errors.fileHandleForReading.readDataToEndOfFile(); task.waitUntilExit()
        guard task.terminationStatus == 0 else {
            throw NSError(domain: "CMD En-Ru", code: Int(task.terminationStatus), userInfo: [NSLocalizedDescriptionKey: String(data: data, encoding: .utf8) ?? "Operation failed"])
        }
    }

    static func sameFiles(_ first: URL, _ second: URL) throws -> Bool {
        func files(_ root: URL) throws -> [String: Data] {
            var result: [String: Data] = [:]
            for relative in try FileManager.default.subpathsOfDirectory(atPath: root.path) {
                let item = root.appendingPathComponent(relative)
                let attributes = try FileManager.default.attributesOfItem(atPath: item.path)
                switch attributes[.type] as? FileAttributeType {
                case .typeRegular:
                    result[relative] = Data([0]) + (try Data(contentsOf: item))
                case .typeSymbolicLink:
                    result[relative] = Data([1]) + Data(try FileManager.default.destinationOfSymbolicLink(atPath: item.path).utf8)
                case .typeDirectory:
                    result[relative] = Data([2])
                default:
                    throw CocoaError(.fileReadUnsupportedScheme)
                }
            }
            return result
        }
        return try files(first) == files(second)
    }

    static func selfTest() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("cmd-en-ru-copy-test-" + UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let first = root.appendingPathComponent("first"), second = root.appendingPathComponent("second")
        try fm.createDirectory(at: first, withIntermediateDirectories: true)
        try fm.createDirectory(at: second, withIntermediateDirectories: true)
        try Data("original".utf8).write(to: first.appendingPathComponent("resource"))
        try fm.copyItem(at: first.appendingPathComponent("resource"), to: second.appendingPathComponent("resource"))
        guard try sameFiles(first, second) else { throw NSError(domain: "CopyTest: identical copies differ", code: 1) }
        try Data("altered".utf8).write(to: second.appendingPathComponent("resource"))
        guard try !sameFiles(first, second) else { throw NSError(domain: "CopyTest: mismatch was not detected", code: 2) }
        try fm.removeItem(at: second.appendingPathComponent("resource"))
        guard try !sameFiles(first, second) else { throw NSError(domain: "CopyTest: mismatch was not detected", code: 2) }
        print("DMG copy integrity tests passed")
    }

    private static func install(source: URL, destination: URL) throws {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("cmd-en-ru-update-" + UUID().uuidString)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }
        let staged = scratch.appendingPathComponent("CMD En-Ru.app")
        try run("/usr/bin/ditto", [source.path, staged.path])
        try run("/usr/bin/codesign", ["--verify", staged.path])
        guard Bundle(url: staged)?.bundleIdentifier == "local.cmdlayout.app", try sameFiles(source, staged) else {
            throw NSError(domain: "CMD En-Ru", code: 1, userInfo: [NSLocalizedDescriptionKey: "Application verification failed"])
        }
        guard fm.isWritableFile(atPath: destination.deletingLastPathComponent().path) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let hadPrevious = fm.fileExists(atPath: destination.path)
        let previous = scratch.appendingPathComponent("previous")
        let backups = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("CMD En-Ru/Backups")
        try fm.createDirectory(at: backups, withIntermediateDirectories: true)
        let archive = backups.appendingPathComponent(UUID().uuidString + ".zip")
        if hadPrevious {
            try fm.createDirectory(at: previous, withIntermediateDirectories: true)
            try run("/usr/bin/ditto", [destination.path, previous.appendingPathComponent("CMD En-Ru.app").path])
            try run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", previous.path, archive.path])
            try run("/usr/bin/unzip", ["-tq", archive.path])
        }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: "local.cmdlayout.app").filter {
            $0.processIdentifier != getpid() && $0.bundleURL?.resolvingSymlinksInPath() == destination
        }
        for app in running { app.terminate() }
        let deadline = Date().addingTimeInterval(8)
        while running.contains(where: { !$0.isTerminated }) && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        guard running.allSatisfy({ $0.isTerminated }) else {
            throw NSError(domain: "CMD En-Ru", code: 2, userInfo: [NSLocalizedDescriptionKey: "The installed app did not quit. Close it and try again."])
        }
        do {
            if hadPrevious { try fm.removeItem(at: destination) }
            try run("/usr/bin/ditto", [staged.path, destination.path])
            try run("/usr/bin/codesign", ["--verify", destination.path])
            guard try sameFiles(staged, destination) else { throw CocoaError(.fileReadCorruptFile) }
            try run("/usr/bin/open", [destination.path])
        } catch {
            // Restore without renaming a registered .app; temporary copies never remain behind.
            try? fm.removeItem(at: destination)
            if hadPrevious {
                do {
                    try run("/usr/bin/ditto", [previous.appendingPathComponent("CMD En-Ru.app").path, destination.path])
                    try? run("/usr/bin/open", [destination.path])
                } catch let restoreError {
                    throw NSError(domain: "CMD En-Ru", code: 3, userInfo: [NSLocalizedDescriptionKey: "Restore failed: \(restoreError.localizedDescription). Backup: \(archive.path)"])
                }
            }
            throw error
        }
    }
}
