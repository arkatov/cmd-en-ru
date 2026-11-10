import Cocoa
import Combine
import CryptoKit

struct ModelFile: Codable, Sendable {
    let url: URL
    let path: String
    let bytes: Int64
    let sha256: String
}

enum DictationError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}

// Only these compiled-in manifest entries can be downloaded. No user-provided URLs.
enum ModelKind: String, Identifiable { case speech, editor; var id: String { rawValue } }
enum ModelActivity: Equatable { case unloaded, loading, ready, processing, failed(String) }
enum DictationVocabulary {
    static let examples = "Дима Аркатов\nDima Arkatov\nCMD En-Ru\nWhisper\nGitHub\nmacOS\nTelegram\nSwiftUI\nFigma"
    static func initial(_ saved: String?) -> String { saved ?? examples }
}

@MainActor final class SpeechModels: ObservableObject {
    static let shared = SpeechModels()
    @Published var progress = 0.0
    @Published var downloading = false
    @Published var error = ""
    @Published var ready = false
    @Published private(set) var diskBytes: [ModelKind: Int64] = [:]
    @Published private(set) var speechActivity: ModelActivity = .unloaded
    @Published private(set) var editorActivity: ModelActivity = .unloaded
    func setActivity(_ state: ModelActivity, for kind: ModelKind) {
        switch kind { case .speech: speechActivity = state; case .editor: editorActivity = state }
    }
    func activity(for kind: ModelKind) -> ModelActivity { kind == .speech ? speechActivity : editorActivity }

    private var task: Task<Void, Never>?
    let root: URL
    let files: [ModelFile]
    var whisper: URL { root.appendingPathComponent("whisper", isDirectory: true) }
    var editor: URL { root.appendingPathComponent("editor.gguf") }
    var size: String { ByteCountFormatter.string(fromByteCount: files.reduce(0) { $0 + $1.bytes }, countStyle: .file) }

    func diskSize(for kind: ModelKind) -> String { ByteCountFormatter.string(fromByteCount: diskBytes[kind] ?? 0, countStyle: .file) }
    private func refreshDiskUsage() {
        var totals: [ModelKind: Int64] = [:]
        for file in files {
            let kind: ModelKind = file.path.hasPrefix("whisper/") ? .speech : .editor
            let values = try? root.appendingPathComponent(file.path).resourceValues(forKeys: [.fileAllocatedSizeKey, .fileSizeKey])
            totals[kind, default: 0] += Int64(values?.fileAllocatedSize ?? values?.fileSize ?? 0)
        }
        diskBytes = totals
    }

    init() {
        root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CMD En-Ru/Models", isDirectory: true)
        let url = Bundle.main.url(forResource: "Models", withExtension: "json")!
        files = (try? JSONDecoder().decode([ModelFile].self, from: Data(contentsOf: url))) ?? []
        refreshDiskUsage()
        ready = !files.isEmpty && FileManager.default.fileExists(atPath: root.appendingPathComponent("verified").path)
            && files.allSatisfy { f in
                (try? root.appendingPathComponent(f.path).resourceValues(forKeys: [.fileSizeKey]).fileSize) == Int(f.bytes)
            }
    }
    func download() {
        guard !downloading, !files.isEmpty else { return }
        downloading = true; error = ""; progress = 0
        task = Task {
            do {
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
                let total = Double(files.reduce(0) { $0 + $1.bytes })
                var completed: Int64 = 0
                for file in files {
                    try Task.checkCancellation()
                    let destination = root.appendingPathComponent(file.path)
                    if try await Self.valid(destination, file) { completed += file.bytes; continue }
                    let previous = completed
                    let downloader = ModelDownload { [weak self] bytes in
                        Task { @MainActor in self?.progress = min(1, Double(previous + bytes) / total) }
                    }
                    let temporary = try await downloader.fetch(file.url)
                    defer { try? FileManager.default.removeItem(at: temporary) }
                    guard try await Self.valid(temporary, file) else {
                        throw DictationError.message("Model verification failed / Не совпала контрольная сумма модели")
                    }
                    try Task.checkCancellation()
                    try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
                    try FileManager.default.moveItem(at: temporary, to: destination)
                    completed += file.bytes; progress = Double(completed) / total; refreshDiskUsage()
                }
                try Data("SHA-256 verified".utf8).write(to: root.appendingPathComponent("verified"), options: .atomic)
                ready = true
            } catch is CancellationError { } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
            refreshDiskUsage(); downloading = false; task = nil
        }
    }
    func cancel() { task?.cancel() }
    func verify() async throws {
        guard !files.isEmpty else { throw DictationError.message("Model manifest missing") }
        for file in files {
            try Task.checkCancellation()
            guard try await Self.valid(root.appendingPathComponent(file.path), file) else {
                ready = false
                throw DictationError.message("Download models first / Сначала загрузите модели")
            }
        }
    }
    nonisolated static func valid(_ url: URL, _ file: ModelFile) async throws -> Bool {
        try await Task.detached(priority: .utility) {
            guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
            defer { try? handle.close() }
            var hash = SHA256(); var count: Int64 = 0
            while let data = try handle.read(upToCount: 4 * 1024 * 1024), !data.isEmpty {
                try Task.checkCancellation(); hash.update(data: data); count += Int64(data.count)
            }
            return count == file.bytes && hash.finalize().map { String(format: "%02x", $0) }.joined() == file.sha256
        }.value
    }
}

private final class ModelDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    let progress: @Sendable (Int64) -> Void
    private let lock = NSLock()
    private var downloadTask: URLSessionDownloadTask?
    private var continuation: CheckedContinuation<URL, Error>?
    private var cancelled = false
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60; config.timeoutIntervalForResource = 3600
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()
    init(progress: @escaping @Sendable (Int64) -> Void) { self.progress = progress }
    func fetch(_ url: URL) async throws -> URL {
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock(); defer { lock.unlock() }
                if cancelled { continuation.resume(throwing: CancellationError()); return }
                self.continuation = continuation
                downloadTask = session.downloadTask(with: url); downloadTask?.resume()
            }
        }, onCancel: { self.lock.lock(); self.cancelled = true; self.downloadTask?.cancel(); self.lock.unlock() })
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        progress(totalBytesWritten)
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        do {
            guard let response = downloadTask.response as? HTTPURLResponse, response.statusCode == 200 else {
                throw DictationError.message("Model download failed / Не удалось загрузить модель")
            }
            let saved = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.moveItem(at: location, to: saved)
            finish(.success(saved))
        } catch { finish(.failure(error)) }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { finish(.failure(error)) }
        session.finishTasksAndInvalidate()
    }
    private func finish(_ result: Result<URL, Error>) {
        lock.lock(); let callback = continuation; continuation = nil; lock.unlock()
        callback?.resume(with: result)
    }
}
