import Foundation

struct LyricLine: Codable, Equatable {
    let time: TimeInterval
    let text: String
}

enum Lyrics {
    static func parseLRC(_ raw: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        var offset = 0.0
        for rawLine in raw.split(whereSeparator: \.isNewline) {
            var rest = rawLine.drop(while: { $0.isWhitespace })
            var times: [TimeInterval] = []
            while rest.first == "[", let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                let parts = tag.split(separator: ":", maxSplits: 1)
                guard parts.count == 2 else { break }
                if parts[0].lowercased() == "offset",
                   let ms = Int(parts[1].trimmingCharacters(in: .whitespaces)) {
                    offset = Double(ms) / 1000
                } else if let minutes = Int(parts[0]), minutes >= 0,
                          let seconds = seconds(parts[1]) {
                    times.append(Double(minutes) * 60 + seconds)
                } else {
                    break
                }
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            for time in times { lines.append(LyricLine(time: time, text: text)) }
        }
        // Positive LRC offsets advance the whole file, even when the tag comes last.
        return lines.map { LyricLine(time: $0.time - offset, text: $0.text) }
            .sorted { $0.time < $1.time }
    }

    private static func seconds(_ tag: Substring) -> Double? {
        let parts = tag.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, (1...2).contains(parts[0].count),
              parts.count == 1 || (1...3).contains(parts[1].count),
              parts.allSatisfy({ $0.allSatisfy(\.isNumber) }),
              let value = Double(tag), value < 60 else { return nil }
        return value
    }

    static func lookup(_ lines: [LyricLine], at position: TimeInterval, duration: TimeInterval)
        -> (current: String, next: String, start: TimeInterval, end: TimeInterval)? {
        guard let first = lines.first, first.time < duration else { return nil }
        guard let index = lines.lastIndex(where: { $0.time <= position }) else {
            return ("", first.text, 0, first.time)
        }
        let line = lines[index]
        if index + 1 < lines.count, lines[index + 1].time < duration {
            let next = lines[index + 1]
            return (line.text, next.text, line.time, next.time)
        }
        return (line.text, "", line.time, duration)
    }
}

struct PlaybackClock: Codable, Equatable {
    let progress: TimeInterval
    let sampledAt: Date
    let isPlaying: Bool
    let duration: TimeInterval

    func position(at date: Date) -> TimeInterval {
        let elapsed = isPlaying ? date.timeIntervalSince(sampledAt) : 0
        return min(duration, max(0, progress + elapsed))
    }

    func date(at position: TimeInterval) -> Date {
        sampledAt.addingTimeInterval(position - progress)
    }

    func lyrics(_ lines: [LyricLine], at now: Date, delay: TimeInterval)
        -> (current: String, next: String, start: Date, end: Date, wake: Date?)? {
        guard let line = Lyrics.lookup(lines, at: position(at: now) - delay, duration: duration)
        else { return nil }
        let start = date(at: line.start + delay)
        let end = date(at: line.end + delay)
        // Advancing the last line must not reschedule its already elapsed end.
        let wake = isPlaying && line.end < duration && line.end + delay < duration
        return (line.current, line.next, start, end, wake ? end : nil)
    }
}

struct LyricsSnapshot: Codable, Equatable {
    static let widgetKind = "LyricsWidget"

    let title: String
    let artist: String
    let lines: [LyricLine]
    let clock: PlaybackClock
    let delay: TimeInterval

    struct Entry {
        let date: Date
        let current: String
        let next: String
        let start: Date?
        let end: Date?
        let isPlaying: Bool
        let finished: Bool
    }

    func entries(from now: Date) -> [Entry] {
        func finished(at date: Date) -> Entry {
            Entry(date: date, current: "", next: "", start: nil, end: nil,
                  isPlaying: false, finished: true)
        }
        func entry(at date: Date, position: TimeInterval) -> Entry {
            let line = Lyrics.lookup(lines, at: position, duration: clock.duration)
            return Entry(date: date, current: line?.current ?? "", next: line?.next ?? "",
                         start: line.map { clock.date(at: $0.start + delay) },
                         end: line.map { clock.date(at: $0.end + delay) },
                         isPlaying: clock.isPlaying, finished: false)
        }

        guard clock.position(at: now) < clock.duration else { return [finished(at: now)] }
        var result = [entry(at: now, position: clock.position(at: now) - delay)]
        guard clock.isPlaying else { return result }
        let end = clock.date(at: clock.duration)
        var previous = now
        for line in lines where line.time < clock.duration {
            let date = clock.date(at: line.time + delay)
            guard date > previous, date < end else { continue }
            result.append(entry(at: date, position: line.time))
            previous = date
        }
        result.append(finished(at: end))
        return result
    }
}
