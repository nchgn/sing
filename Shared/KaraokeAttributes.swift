import ActivityKit
import Foundation

struct KaraokeAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let title: String
        let artist: String
        let currentLine: String
        let nextLine: String
        let lineStart: Date?
        let lineEnd: Date?
        let isPlaying: Bool

        init(title: String = "", artist: String = "", currentLine: String = "",
             nextLine: String = "", lineStart: Date? = nil, lineEnd: Date? = nil,
             isPlaying: Bool = false) {
            // Bound UTF-8 bytes even for long sequences of combining characters.
            func short(_ text: String) -> String {
                String(decoding: text.utf8.prefix(180).map { $0 < 32 ? 32 : $0 }, as: UTF8.self)
            }
            self.title = short(title)
            self.artist = short(artist)
            self.currentLine = short(currentLine)
            self.nextLine = short(nextLine)
            self.lineStart = lineStart
            self.lineEnd = lineEnd
            self.isPlaying = isPlaying
        }

        var displayLine: String {
            if title.isEmpty { return "Paused" }
            if lineStart == nil { return "No synced lyrics" }
            return currentLine.isEmpty ? "♪" : currentLine
        }
    }
}
