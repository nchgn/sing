import ActivityKit
import SwiftUI
import WidgetKit

struct LyricsLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KaraokeAttributes.self) { context in
            LockScreenView(state: context.state)
                .padding()
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.mint)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    LockScreenView(state: context.state)
                }
            } compactLeading: {
                Image(systemName: context.state.isPlaying ? "music.note" : "pause.fill")
                    .foregroundStyle(.mint)
            } compactTrailing: {
                Text(context.state.title)
                    .font(.caption2)
                    .lineLimit(1)
            } minimal: {
                Image(systemName: context.state.isPlaying ? "music.note" : "pause.fill")
                    .foregroundStyle(.mint)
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
                    .foregroundStyle(.mint)
                    .lineLimit(2)
            }
            HStack(spacing: 6) {
                if !state.isPlaying {
                    Image(systemName: "pause.fill")
                        .foregroundStyle(.mint)
                }
                Text(state.displayLine)
                    .font(family == .small ? .title2.bold() : .headline.bold())
                    .lineLimit(3)
                    .minimumScaleFactor(0.55)
            }
            .layoutPriority(1)
            if !state.nextLine.isEmpty {
                Text(state.nextLine)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            if state.isPlaying, let start = state.lineStart, let end = state.lineEnd, start < end {
                ProgressView(timerInterval: start...end, countsDown: false)
                    .labelsHidden()
                    .tint(.mint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
    }
}
