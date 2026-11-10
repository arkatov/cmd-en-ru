import Cocoa
import Combine
import CryptoKit

enum CorrectionKind: String { case layout, spelling }

struct CorrectionProfile: Codable {
    var salt = UUID().uuidString
    var ignored = Set<String>()
    var counts: [String: Int] = [:]
    static let limit = 2048
    static func token(_ value: String) -> String? {
        let word = value.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)).lowercased()
        guard (3...40).contains(word.count), word.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) || "-';[],.`".unicodeScalars.contains($0) }) else { return nil }
        return word
    }
    func digest(_ word: String) -> String {
        SHA256.hash(data: Data((salt + ":" + word).utf8)).map { String(format: "%02x", $0) }.joined()
    }
    func protects(_ word: String) -> Bool { Self.token(word).map { ignored.contains(digest($0)) } ?? false }
    mutating func count(_ event: String) { counts[event] = min(1_000_000_000, max(0, min(1_000_000_000, counts[event] ?? 0)) + 1) }
    mutating func reject(_ word: String) {
        guard let token = Self.token(word) else { return }
        let key = digest(token)
        if ignored.count < Self.limit || ignored.contains(key) { ignored.insert(key) }
    }
    mutating func reset() { self = CorrectionProfile() }
}

@MainActor final class CorrectionLearning: ObservableObject {
    static let shared = CorrectionLearning()
    @Published private(set) var profile: CorrectionProfile
    private var saveTask: Task<Void, Never>?
    private var expireTask: Task<Void, Never>?
    private struct Recent {
        let target: InsertionTarget
        let range: CFRange
        let source: String
        let began: UInt64
    }
    private var recent: Recent?
    private var revision: UInt64 = 0
    private init() {
        if let data = UserDefaults.standard.data(forKey: "correctionProfile"), data.count <= 512_000,
           let saved = try? JSONDecoder().decode(CorrectionProfile.self, from: data), saved.ignored.count <= CorrectionProfile.limit, UUID(uuidString: saved.salt) != nil,
           saved.ignored.allSatisfy({ $0.count == 64 && $0.allSatisfy({ "0123456789abcdef".contains($0) }) }) {
            profile = saved
        } else { profile = CorrectionProfile() }
    }
    var enabled: Bool { UserDefaults.standard.object(forKey: "correctionLearningEnabled") as? Bool ?? true }
    func protects(_ word: String) -> Bool { profile.protects(word) }
    func record(_ event: String) {
        profile.count(event)
        if event == "undone" { saveTask?.cancel(); persist() } else { saveSoon() }
    }
    func applied(target: InsertionTarget, range: CFRange, source: String, replacement: String, kind: CorrectionKind) {
        revision &+= 1
        expireTask?.cancel()
        let stamp = revision
        recent = nil
        let began = DispatchTime.now().uptimeNanoseconds
        Task { @MainActor in
            for _ in 0..<6 {
                try? await Task.sleep(nanoseconds: 25_000_000)
                guard revision == stamp, target.stillFocused(compareSelection: false) else { return }
                if LayoutCorrection.text(target, range: CFRange(location: range.location, length: replacement.utf16.count)) == replacement {
                    record(kind.rawValue)
                    recent = enabled && source.utf16.count <= 64 ? Recent(target: target, range: range, source: source, began: began) : nil
                    expireTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 10_000_000_000)
                        if !Task.isCancelled, revision == stamp { recent = nil }
                    }
                    return
                }
            }
            record("unverified")
        }
    }
    func afterUndo() {
        guard enabled, let item = recent else { return }
        let stamp = revision
        let now = DispatchTime.now().uptimeNanoseconds
        guard now >= item.began, now - item.began <= 10_000_000_000 else { return }
        Task { @MainActor in
            for _ in 0..<6 {
                try? await Task.sleep(nanoseconds: 25_000_000)
                guard enabled, revision == stamp, recent != nil, item.target.stillFocused(compareSelection: false) else { return }
                let range = CFRange(location: item.range.location, length: item.source.utf16.count)
                if LayoutCorrection.text(item.target, range: range) == item.source {
                    recent = nil; expireTask?.cancel(); revision &+= 1
                    profile.reject(item.source); record("undone"); return
                }
            }
        }
    }
    func reset() { revision &+= 1; expireTask?.cancel(); saveTask?.cancel(); recent = nil; profile.reset(); persist() }
    private func persist() {
        guard let data = try? JSONEncoder().encode(profile) else { return }
        UserDefaults.standard.set(data, forKey: "correctionProfile")
    }
    private func saveSoon() {
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            persist()
        }
    }
}
