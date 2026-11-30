import Foundation

public struct HighScoreEntry: Codable, Equatable, Sendable {
    public let initials: String
    public let score: Int
    public let wave: Int

    public init(initials: String, score: Int, wave: Int) {
        let cleaned = initials
            .uppercased()
            .filter { $0.isLetter || $0.isNumber || $0 == " " }
            .prefix(3)
        let padded = String(cleaned).padding(toLength: 3, withPad: " ", startingAt: 0)
        self.initials = padded
        self.score = max(0, score)
        self.wave = max(1, wave)
    }
}

public final class HighScoreStore {
    public static let maxEntries = 8

    public static let defaultEntries: [HighScoreEntry] = [
        HighScoreEntry(initials: "DTF", score: 18_500, wave: 9),
        HighScoreEntry(initials: "RJC", score: 15_200, wave: 8),
        HighScoreEntry(initials: "JED", score: 12_800, wave: 7),
        HighScoreEntry(initials: "SAM", score: 10_400, wave: 6),
        HighScoreEntry(initials: "ACE", score: 8_600, wave: 5),
        HighScoreEntry(initials: "MAX", score: 7_100, wave: 4),
        HighScoreEntry(initials: "NEO", score: 5_800, wave: 3),
        HighScoreEntry(initials: "ARC", score: 4_500, wave: 2)
    ]

    public let fileURL: URL
    public private(set) var entries: [HighScoreEntry]

    public var topScore: Int {
        entries.first?.score ?? 0
    }

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.fileURL = appSupport
                .appendingPathComponent("MissileCommand", isDirectory: true)
                .appendingPathComponent("highscores.json")
        }
        self.entries = Self.defaultEntries
        load()
    }

    public func qualifies(score: Int) -> Bool {
        guard score > 0 else { return false }
        if entries.count < Self.maxEntries {
            return true
        }
        return score > (entries.last?.score ?? 0)
    }

    @discardableResult
    public func record(initials: String, score: Int, wave: Int) -> [HighScoreEntry] {
        let entry = HighScoreEntry(initials: initials, score: score, wave: wave)
        entries.append(entry)
        entries.sort { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            return lhs.wave > rhs.wave
        }
        if entries.count > Self.maxEntries {
            entries = Array(entries.prefix(Self.maxEntries))
        }
        save()
        return entries
    }

    public func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            entries = Self.defaultEntries
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try JSONDecoder().decode([HighScoreEntry].self, from: data)
            if !decoded.isEmpty {
                entries = Array(
                    decoded
                        .sorted { $0.score != $1.score ? $0.score > $1.score : $0.wave > $1.wave }
                        .prefix(Self.maxEntries)
                )
            }
        } catch {
            entries = Self.defaultEntries
        }
    }

    public func save() {
        do {
            let dir = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(entries)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // Best-effort local persistence; ignore filesystem errors silently.
        }
    }
}
