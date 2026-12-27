import SwiftUI
import WidgetKit

private struct LyricsWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: LyricsSnapshot?
    let line: LyricsSnapshot.Entry?
}

private struct LyricsProvider: TimelineProvider {
    func placeholder(in context: Context) -> LyricsWidgetEntry {
        preview()
    }

    func getSnapshot(in context: Context, completion: @escaping (LyricsWidgetEntry) -> Void) {
        if context.isPreview {
            completion(preview())
        } else {
            let now = Date()
            let snapshot = SnapshotStore.load()
            completion(LyricsWidgetEntry(date: now, snapshot: snapshot,
                                         line: snapshot?.entries(from: now).first))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LyricsWidgetEntry>) -> Void) {
        let now = Date()
        guard let snapshot = SnapshotStore.load() else {
            completion(Timeline(entries: [LyricsWidgetEntry(date: now, snapshot: nil, line: nil)],
                                policy: .never))
            return
        }
        let entries = snapshot.entries(from: now).map {
            LyricsWidgetEntry(date: $0.date, snapshot: snapshot, line: $0)
        }
        completion(Timeline(entries: entries, policy: .never))
    }

    private func preview() -> LyricsWidgetEntry {
        let now = Date()
        let snapshot = LyricsSnapshot(title: "Mint Horizon", artist: "Sing Preview",
            lines: [LyricLine(time: 0, text: "Paper moons above the pines"),
                    LyricLine(time: 10, text: "Paint the dawn in mint-green lines")],
            clock: PlaybackClock(progress: 3, sampledAt: now, isPlaying: true, duration: 20),
            delay: 0)
        return LyricsWidgetEntry(date: now, snapshot: snapshot, line: snapshot.entries(from: now).first)
    }
}

struct LyricsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LyricsSnapshot.widgetKind, provider: LyricsProvider()) { entry in
            LyricsWidgetView(entry: entry)
        }
        .supportedFamilies([.systemSmall])
        .configurationDisplayName("Lyrics")
        .description("Synced lyrics for the song playing on Spotify.")
    }
}

private struct LyricsWidgetView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let entry: LyricsWidgetEntry

    private var fullColor: Bool { renderingMode == .fullColor && showsBackground }
    private var secondaryStyle: AnyShapeStyle {
        fullColor ? AnyShapeStyle(Color.white.opacity(0.65)) : AnyShapeStyle(.secondary)
    }

    var body: some View {
        VStack(spacing: 6) {
            Spacer(minLength: 0)
            if let snapshot = entry.snapshot, let line = entry.line {
                if line.finished {
                    Text("♪")
                } else {
                    if !line.isPlaying {
                        Image(systemName: "pause.fill")
                            .font(.caption)
                            .accessibilityLabel("Paused")
                    }
                    if snapshot.lines.isEmpty {
                        Text("No synced lyrics")
                        Text(snapshot.title)
                            .font(.system(size: 13))
                            .foregroundStyle(secondaryStyle)
                            .lineLimit(2)
                    } else {
                        Text(line.current.isEmpty ? "♪" : line.current)
                            .layoutPriority(1)
                        if !line.next.isEmpty {
                            Text(line.next)
                                .font(.system(size: 13))
                                .foregroundStyle(secondaryStyle)
                                .lineLimit(2)
                        }
                    }
                }
            } else {
                Text("Open Sing and tap Start")
            }
            Spacer(minLength: 0)
            if let line = entry.line, line.isPlaying, !line.finished,
               let start = line.start, let end = line.end, start < end {
                ProgressView(timerInterval: start...end, countsDown: false)
                    .labelsHidden()
                    .tint(fullColor ? .mint : .primary)
            }
        }
        .font(.system(size: 20, weight: .bold, design: .rounded))
        .lineLimit(4)
        .minimumScaleFactor(0.6)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(fullColor ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.02, green: 0.22, blue: 0.22), .black],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}
