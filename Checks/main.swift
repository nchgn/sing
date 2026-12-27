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
print("Sing checks passed")
