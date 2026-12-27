import ActivityKit
import SwiftUI
import WidgetKit

struct LyricsLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KaraokeAttributes.self) { context in
            LockScreenView(state: context.state)
                .padding()
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    LockScreenView(state: context.state)
                }
            } compactLeading: {
                Image(systemName: context.state.isPlaying ? "music.note" : "pause.fill")
                    .foregroundStyle(.white)
            } compactTrailing: {
                Text(context.state.title)
                    .font(.caption2)
                    .foregroundStyle(.white)
                    .lineLimit(1)
            } minimal: {
                Image(systemName: context.state.isPlaying ? "music.note" : "pause.fill")
                    .foregroundStyle(.white)
            }
        }
        .supplementalActivityFamilies([.small])
    }
}

private struct LockScreenView: View {
    @Environment(\.activityFamily) private var family
    let state: KaraokeAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !state.title.isEmpty && (family != .small || state.lineStart == nil) {
                Text("\(state.title) · \(state.artist)")
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(2)
            }
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: 4) {
                    currentLine
                    if !state.nextLine.isEmpty {
                        Text(state.nextLine)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(2)
                            .minimumScaleFactor(0.9)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                currentLine
                    .fixedSize(horizontal: false, vertical: true)
                currentLine
            }
            .layoutPriority(1)
            if state.isPlaying, let start = state.lineStart, let end = state.lineEnd, start < end {
                ProgressView(timerInterval: start...end, countsDown: false)
                    .labelsHidden()
                    .tint(.white)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
    }

    private var currentLine: some View {
        HStack(spacing: 6) {
            if !state.isPlaying {
                Image(systemName: "pause.fill")
                    .foregroundStyle(.white)
            }
            Text(state.displayLine)
                .font(family == .small ? .title2.weight(.semibold) : .headline.weight(.semibold))
                .lineLimit(5)
                .minimumScaleFactor(0.75)
        }
    }
}
