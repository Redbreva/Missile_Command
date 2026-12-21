import BBCHighScores
import Foundation

public struct HighScoreEntry: BBCHighScoreRecord {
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
    private let store: BBCHighScoreStore<HighScoreEntry>

    public var entries: [HighScoreEntry] { store.entries }
    public var topScore: Int { store.highest }

    public init(fileURL: URL? = nil) {
        let resolvedURL = fileURL ?? BBCHighScoreStore<HighScoreEntry>.defaultURL(appFolder: "MissileCommand")
        self.fileURL = resolvedURL
        self.store = BBCHighScoreStore(
            fileURL: resolvedURL,
            maxEntries: Self.maxEntries,
            defaultHighest: 0,
            seed: Self.defaultEntries,
            prettyPrint: true,
            sort: { $0.score != $1.score ? $0.score > $1.score : $0.wave > $1.wave }
        )
    }

    public func qualifies(score: Int) -> Bool {
        store.qualifies(score)
    }

    @discardableResult
    public func record(initials: String, score: Int, wave: Int) -> [HighScoreEntry] {
        store.insert(HighScoreEntry(initials: initials, score: score, wave: wave))
        return store.entries
    }

    public func load() { store.reload() }
    public func save() { store.save() }
}
