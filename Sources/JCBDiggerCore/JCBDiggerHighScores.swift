import BBCHighScores
import Foundation

public final class JCBDiggerHighScoreStore {
    private let inner: BBCHighScoreStore<BBCHighScoreEntry>

    public static var defaultFileURL: URL {
        BBCHighScoreStore<BBCHighScoreEntry>.defaultURL(appFolder: "JCB Digger", filename: "highscores.json")
    }

    /// Default Top-8 table seeded verbatim from Acornsoft's &3314..&33DE ("Acornsoft", 1,000 pts).
    public static func defaultEntries() -> [BBCHighScoreEntry] {
        (0..<8).map { _ in BBCHighScoreEntry(name: "Acornsoft", score: 1000, level: 1) }
    }

    public init(fileURL: URL? = nil) {
        self.inner = BBCHighScoreStore(
            fileURL: fileURL ?? Self.defaultFileURL,
            maxEntries: 8,
            defaultHighest: 1000,
            seed: Self.defaultEntries(),
            prettyPrint: true
        )
    }

    public var entries: [BBCHighScoreEntry] { inner.entries }
    public var highest: Int { inner.highest }

    public func qualifies(_ score: Int) -> Bool {
        inner.qualifies(score)
    }

    @discardableResult
    public func insert(name: String, score: Int, level: Int) -> Int? {
        let clean = BBCHighScoreStore<BBCHighScoreEntry>.sanitizeName(name, maxLength: 19, fallback: "Player", uppercase: false)
        return inner.insert(BBCHighScoreEntry(name: clean, score: score, level: max(1, level)))
    }
}
