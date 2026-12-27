import Foundation

func check(_ condition: Bool, _ message: String) {
    if !condition {
        print("FAIL: \(message)")
        exit(1)
    }
}

let lines = Lyrics.parseLRC("""
[ar:Artist]
[ti:Title]
[00:04.125][00:01.5] Chorus
[00:03.25]
[00:60.0]invalid
[00:01.2345]invalid
[00:02.5]Chorus
[offset:+250]
""")
check(lines == [
    LyricLine(time: 1.25, text: "Chorus"),
    LyricLine(time: 2.25, text: "Chorus"),
    LyricLine(time: 3, text: ""),
    LyricLine(time: 3.875, text: "Chorus")
], "timestamps, order, fractional seconds, offset, gaps and metadata")
check(Lyrics.parseLRC("[offset:-500]\r\n[01:00]Hi").first?.time == 60.5, "negative offset and CRLF")
check(Lyrics.lookup([], at: 1, duration: 5) == nil, "missing lyrics")
let intro = Lyrics.lookup(lines, at: 0, duration: 5)
check(intro?.current == "" && intro?.next == "Chorus" && intro?.end == 1.25, "intro")
let repeated = Lyrics.lookup(lines, at: 2.25, duration: 5)
check(repeated?.start == 2.25 && repeated?.end == 3 && repeated?.next == "", "repeated text at boundary")
let gap = Lyrics.lookup(lines, at: 3.5, duration: 5)
check(gap?.current == "" && gap?.next == "Chorus" && gap?.end == 3.875, "instrumental")
let last = Lyrics.lookup(lines, at: 4, duration: 5)
check(last?.current == "Chorus" && last?.next == "" && last?.end == 5, "last line")
let sample = Date(timeIntervalSince1970: 100)
let clock = PlaybackClock(progress: 2, sampledAt: sample, isPlaying: true, duration: 5)
check(clock.position(at: sample.addingTimeInterval(1.5)) == 3.5, "extrapolation")
check(clock.position(at: sample.addingTimeInterval(10)) == 5, "duration clamp")
check(clock.position(at: sample.addingTimeInterval(-5)) == 0, "zero clamp")
check(clock.date(at: 3) == sample.addingTimeInterval(1), "boundary date")
let paused = PlaybackClock(progress: 2, sampledAt: sample, isPlaying: false, duration: 5)
check(paused.position(at: sample.addingTimeInterval(20)) == 2, "pause")
let delayed = clock.lyrics(lines, at: sample, delay: 0.5)
check(delayed?.start == sample.addingTimeInterval(-0.25) &&
      delayed?.wake == sample.addingTimeInterval(0.75), "Bluetooth delay shifts the bar and wake")
check(paused.lyrics(lines, at: sample, delay: 0)?.wake == nil, "no wake while paused")
let advanced = clock.lyrics(lines, at: sample.addingTimeInterval(2.5), delay: -1)
check(advanced?.end == sample.addingTimeInterval(2) && advanced?.wake == nil, "no wake past last line")
let snapshot = LyricsSnapshot(title: "Test song", artist: "Test artist", lines: lines,
                              clock: clock, delay: 0)
let timeline = snapshot.entries(from: sample)
check(timeline.count == 5 && timeline[0].date == sample &&
      timeline[0].current == "Chorus" && timeline[0].next == "Chorus" &&
      timeline[0].start == sample.addingTimeInterval(-0.75) &&
      timeline[0].end == sample.addingTimeInterval(0.25), "snapshot from mid-song")
check(timeline.map(\.date) == [0, 0.25, 1, 1.875, 3].map { sample.addingTimeInterval($0) },
      "exact later line dates and song end")
check(timeline[2].current == "" && timeline[2].next == "Chorus" &&
      timeline.last?.finished == true, "instrumental and finished entries")
let shifted = LyricsSnapshot(title: "Test song", artist: "Test artist", lines: lines,
                             clock: clock, delay: 0.5).entries(from: sample)
check(shifted.map(\.date) == [0, 0.75, 1.5, 2.375, 3].map { sample.addingTimeInterval($0) } &&
      shifted[0].start == sample.addingTimeInterval(-0.25), "snapshot delay shift")
let frozen = LyricsSnapshot(title: "Test song", artist: "Test artist", lines: lines,
                            clock: paused, delay: 0).entries(from: sample.addingTimeInterval(20))
check(frozen.count == 1 && frozen[0].date == sample.addingTimeInterval(20) &&
      frozen[0].current == "Chorus" && !frozen[0].isPlaying && !frozen[0].finished,
      "paused snapshot has one current entry")
let empty = LyricsSnapshot(title: "Test song", artist: "Test artist", lines: [],
                           clock: clock, delay: 0).entries(from: sample)
check(empty.count == 2 && empty[0].current.isEmpty && empty[0].next.isEmpty &&
      empty[0].start == nil && empty[0].end == nil && empty[1].finished,
      "no lyrics still schedules song end")
let ended = snapshot.entries(from: sample.addingTimeInterval(4))
check(ended.count == 1 && ended[0].finished && !ended[0].isPlaying &&
      ended[0].date == sample.addingTimeInterval(4), "ended song has one finished entry")
let duplicates = LyricsSnapshot(title: "Test song", artist: "Test artist",
    lines: [LyricLine(time: 2, text: "A"), LyricLine(time: 3, text: "B"),
            LyricLine(time: 3, text: "C"), LyricLine(time: 5, text: "Outside")],
    clock: clock, delay: 0).entries(from: sample)
for entries in [timeline, shifted, duplicates] {
    check(zip(entries, entries.dropFirst()).allSatisfy { $0.date < $1.date },
          "snapshot dates strictly increasing, including duplicate timestamps")
}
check(duplicates.count == 3 && duplicates[1].current == "C", "duplicate boundary uses lookup")
let encoded = try JSONEncoder().encode(snapshot)
check(try JSONDecoder().decode(LyricsSnapshot.self, from: encoded) == snapshot,
      "snapshot JSON round trip")
print("Sing checks passed")
