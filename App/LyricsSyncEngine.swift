import Combine
import ActivityKit
import Foundation
import WidgetKit

@MainActor
final class LyricsSyncEngine: ObservableObject {
    typealias Content = KaraokeAttributes.ContentState

    enum State {
        case stopped(String)
        case idle
        case track(SpotifyTrack)
        case limited(Date)
        case unavailable(String)
    }

    @Published private(set) var state: State = .stopped("Tap Start to see lyrics.")
    @Published private(set) var content = Content()
    @Published var delay = UserDefaults.standard.integer(forKey: "delayTenths") {
        didSet {
            UserDefaults.standard.set(delay, forKey: "delayTenths")
            render()
        }
    }

    private let audio = BackgroundAudio()
    private var activity: Activity<KaraokeAttributes>?
    private var monitor: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?
    private var lineTask: Task<Void, Never>?
    private var updateTask: Task<Void, Never>?
    private var cache: [String: [LyricLine]] = [:]
    private var lastPublished: LyricsSnapshot?
    private var snapshotCleared = false

    init() {
        for orphan in Activity<KaraokeAttributes>.activities {
            Task { await orphan.end(nil, dismissalPolicy: .immediate) }
        }
        if let until = SpotifyClient.retryAfter {
            state = .stopped(SpotifyError.limited(until).localizedDescription)
        }
    }

    var statusMessage: String {
        switch state {
        case .stopped(let message), .unavailable(let message): return message
        case .limited(let until): return SpotifyError.limited(until).localizedDescription
        case .idle: return "Paused · Waiting for a song on Spotify"
        case .track(let track):
            if cache[track.id] == nil {
                return lyricsTask == nil ? "Couldn't load lyrics. Retrying…" : "Finding lyrics…"
            }
            return track.clock.isPlaying ? "Playing" : "Paused"
        }
    }

    func start() {
        guard case .stopped = state else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            stop("Enable Live Activities for Sing in Settings.")
            return
        }
        do {
            try audio.start { [weak self] in self?.stop("Audio interrupted. Tap Start again.") }
            let initial = ActivityContent(state: Content(), staleDate: Date().addingTimeInterval(8 * 3600))
            let live = try Activity.request(attributes: KaraokeAttributes(), content: initial)
            activity = live
            state = .idle
            render()
            monitor = Task {
                for await update in live.activityStateUpdates {
                    guard !Task.isCancelled, activity?.id == live.id else { return }
                    // ponytail: iOS ends a Live Activity after eight hours.
                    if update == .ended || update == .dismissed {
                        stop("Live Activity ended. Tap Start again.")
                        return
                    }
                }
            }
            pollTask = Task { await poll() }
        } catch {
            stop("Couldn't start audio or Live Activity.")
        }
    }

    func stop(_ message: String = "Sing stopped. Tap Start to resume.") {
        monitor?.cancel()
        pollTask?.cancel()
        lyricsTask?.cancel()
        lyricsTask = nil
        lineTask?.cancel()
        audio.stop()
        if let activity {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        activity = nil
        state = .stopped(message)
        content = Content()
        clearSnapshot()
    }

    private func poll() async {
        while !Task.isCancelled {
            let start = Date()
            var nextPoll = start.addingTimeInterval(15)
            do {
                let track = try await SpotifyClient.fetchCurrentlyPlaying()
                try Task.checkCancellation()
                if let track {
                    accept(track)
                    let clock = track.clock
                    if clock.isPlaying {
                        nextPoll = start.addingTimeInterval(5)
                        let end = clock.date(at: clock.duration).addingTimeInterval(0.3)
                        if end > Date() { nextPoll = min(nextPoll, end) }
                    }
                } else {
                    pause(.idle)
                }
            } catch {
                guard !Task.isCancelled else { return }
                switch error {
                case SpotifyError.login:
                    stop(SpotifyError.login.localizedDescription)
                    return
                case SpotifyError.limited(let until):
                    pause(.limited(until))
                    nextPoll = until
                default:
                    // Losing coverage must not blank the lyrics: the clock keeps running until the track ends.
                    if case .track(let track) = state, track.clock.isPlaying,
                       track.clock.position(at: Date()) < track.clock.duration {
                        nextPoll = Date().addingTimeInterval(5)
                        break
                    }
                    let message = (error as? SpotifyError)?.localizedDescription
                        ?? "Couldn't reach Spotify. Retrying…"
                    pause(.unavailable(message))
                }
            }
            try? await Task.sleep(for: .seconds(max(0.1, nextPoll.timeIntervalSinceNow)))
        }
    }

    private func pause(_ newState: State) {
        lyricsTask?.cancel()
        lyricsTask = nil
        state = newState
        render()
    }

    private func accept(_ track: SpotifyTrack) {
        if case .track(let old) = state, old.id == track.id {
            // Keep the same line dates across polls with only network jitter.
            let clock = track.clock
            let drift = old.clock.position(at: clock.sampledAt) - clock.progress
            if old.clock.isPlaying != clock.isPlaying || abs(drift) > (clock.isPlaying ? 0.1 : 0) {
                state = .track(track)
                render()
            }
        } else {
            lyricsTask?.cancel()
            lyricsTask = nil
            state = .track(track)
            render()
        }
        guard cache[track.id] == nil, lyricsTask == nil else { return }
        lyricsTask = Task {
            let lines = try? await LyricsClient.fetchLyrics(for: track)
            guard !Task.isCancelled, case .track(let current) = state, current.id == track.id else { return }
            lyricsTask = nil
            // A successful miss is [], a failed request stays uncached.
            cache[track.id] = lines
            state = .track(current)
            render()
        }
    }

    private func render() {
        lineTask?.cancel()
        if case .track(let track) = state {
            let snapshot = LyricsSnapshot(title: track.name, artist: track.artist,
                                          lines: cache[track.id] ?? [], clock: track.clock,
                                          delay: Double(delay) / 10)
            if snapshot != lastPublished {
                lastPublished = nil
                snapshotCleared = false
                if SnapshotStore.save(snapshot) {
                    lastPublished = snapshot
                    WidgetCenter.shared.reloadTimelines(ofKind: LyricsSnapshot.widgetKind)
                }
            }
        } else {
            clearSnapshot()
        }
        guard let activity else { return }
        var next = Content()
        var stale = Date().addingTimeInterval(8 * 3600)
        if case .track(let track) = state {
            let clock = track.clock
            let line = clock.lyrics(cache[track.id] ?? [], at: Date(), delay: Double(delay) / 10)
            next = Content(title: track.name, artist: track.artist,
                           currentLine: line?.current ?? "", nextLine: line?.next ?? "",
                           lineStart: line?.start, lineEnd: line?.end,
                           isPlaying: clock.isPlaying)
            if clock.isPlaying {
                stale = (line?.end ?? clock.date(at: clock.duration)).addingTimeInterval(30)
            }
            if let wake = line?.wake {
                lineTask = Task {
                    try? await Task.sleep(for: .seconds(max(0, wake.timeIntervalSinceNow)))
                    if !Task.isCancelled { render() }
                }
            }
        }

        guard next != content else { return }
        content = next
        let previous = updateTask
        updateTask = Task {
            await previous?.value
            guard self.activity?.id == activity.id, content == next else { return }
            await activity.update(ActivityContent(state: next, staleDate: stale))
        }
    }

    private func clearSnapshot() {
        guard !snapshotCleared else { return }
        SnapshotStore.clear()
        lastPublished = nil
        snapshotCleared = true
        WidgetCenter.shared.reloadTimelines(ofKind: LyricsSnapshot.widgetKind)
    }
}
