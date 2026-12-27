import SwiftUI

struct KaraokeLyrics: View {
    let content: KaraokeAttributes.ContentState
    let songID: String
    let statusMessage: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var lyricSize = 46
    @State private var displayed: KaraokeAttributes.ContentState
    @State private var displayedSong: String
    @State private var lines: [Line]
    @State private var nextID = 2
    @State private var groupID = 0
    @State private var lastProgress: Double

    private struct Line: Identifiable {
        let id: Int
        let text: String
    }

    init(content: KaraokeAttributes.ContentState, songID: String, statusMessage: String) {
        self.content = content
        self.songID = songID
        self.statusMessage = statusMessage
        _displayed = State(initialValue: content)
        _displayedSong = State(initialValue: songID)
        _lines = State(initialValue: [Line(id: 0, text: content.displayLine)]
            + (content.nextLine.isEmpty ? [] : [Line(id: 1, text: content.nextLine)]))
        _lastProgress = State(initialValue: Self.progress(at: Date(), start: content.lineStart,
            end: content.lineEnd, characterCount: content.displayLine.count))
    }

    static func progress(at date: Date, start: Date?, end: Date?, characterCount: Int) -> Double {
        guard let start, let end else { return 1 }
        let duration = min(end.timeIntervalSince(start), max(1.2, Double(characterCount) * 0.09))
        guard duration > 0 else { return date < start ? 0 : 1 }
        return min(1, max(0, date.timeIntervalSince(start) / duration))
    }

    private static func isLyric(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.rangeOfCharacter(from: .alphanumerics) != nil
            && !["no synced lyrics", "paused", "finding lyrics…"].contains(text.lowercased())
    }

    private var hasLyrics: Bool {
        displayed.lineStart != nil && Self.isLyric(displayed.displayLine)
    }

    var body: some View {
        VStack(spacing: 24) {
            TimelineView(.animation(paused: !displayed.isPlaying || !hasLyrics || lastProgress >= 1)) { timeline in
                let progress = displayed.isPlaying && hasLyrics
                    ? Self.progress(at: timeline.date, start: displayed.lineStart,
                                    end: displayed.lineEnd, characterCount: displayed.displayLine.count)
                    : lastProgress
                ZStack(alignment: .top) {
                    VStack(spacing: 24) {
                        ForEach(lines) { line in
                            let current = line.id == lines.first?.id
                            let scale: CGFloat = current || reduceMotion ? 1 : 0.65
                            let text = current && content.lineStart == nil
                                ? (statusMessage == "Playing" || statusMessage == "Paused"
                                    ? "No synced lyrics" : "♪")
                                : line.text
                            ScaledLyricLayout(scale: scale) {
                                Text(text)
                                    .font(.system(size: lyricSize * min(1, max(0.6, 60 / Double(max(1, text.count)))),
                                                  weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .textRenderer(LyricRenderer(progress: current ? progress : 0,
                                        enabled: Self.isLyric(text) && (!current || hasLyrics)))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity)
                                    .scaleEffect(scale, anchor: .top)
                            }
                            .transition(reduceMotion ? .opacity : .asymmetric(
                                insertion: .offset(y: 24).combined(with: .opacity),
                                removal: .offset(y: -32).combined(with:
                                    .opacity.animation(.easeOut(duration: 0.12)))))
                            .accessibilityLabel(text)
                        }
                    }
                    .id(groupID)
                    .transition(.opacity)
                }
                .onChange(of: progress, initial: true) { _, value in
                    if displayed.isPlaying { lastProgress = value }
                }
            }
            if statusMessage != "Playing", statusMessage != "Paused" {
                Text(statusMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .onChange(of: content) { _, _ in update() }
        .onChange(of: songID) { _, _ in update() }
    }

    private func update() {
        let sameSong = songID == displayedSong
        let sameText = content.displayLine == displayed.displayLine
        let startShift = abs((content.lineStart ?? .distantPast)
            .timeIntervalSince(displayed.lineStart ?? .distantPast))
        // Pause/resume remaps wall-clock dates without changing the lyric occurrence.
        let sameLine = sameSong && sameText
            && (startShift < 0.75 || !content.isPlaying || !displayed.isPlaying)

        if sameLine {
            displayed = content
            // Never recalculate from the synthetic paused dates.
            if content.isPlaying {
                lastProgress = Self.progress(at: Date(), start: content.lineStart,
                    end: content.lineEnd, characterCount: content.displayLine.count)
            }
            if lines.dropFirst().first?.text != (content.nextLine.isEmpty ? nil : content.nextLine) {
                withAnimation(.easeInOut(duration: 0.18)) {
                    lines = Array(lines.prefix(1))
                    appendNext()
                }
            }
            return
        }

        let adjacent: Bool
        if let end = displayed.lineEnd, let start = content.lineStart {
            adjacent = abs(start.timeIntervalSince(end)) < 0.75
        } else {
            adjacent = false
        }
        let promote = sameSong && adjacent && displayed.isPlaying && content.isPlaying
            && lines.dropFirst().first?.text == content.displayLine && !reduceMotion
        withAnimation(promote ? .spring(duration: 0.5, bounce: 0) : .easeInOut(duration: 0.18)) {
            if promote {
                lines.removeFirst()
            } else {
                groupID += 1
                lines = [Line(id: nextID, text: content.displayLine)]
                nextID += 1
            }
            appendNext()
            displayed = content
            displayedSong = songID
            lastProgress = Self.progress(at: Date(), start: content.lineStart,
                end: content.lineEnd, characterCount: content.displayLine.count)
        }
    }

    private func appendNext() {
        if !content.nextLine.isEmpty {
            lines.append(Line(id: nextID, text: content.nextLine))
            nextID += 1
        }
    }
}

private struct ScaledLyricLayout: Layout {
    var scale: CGFloat

    var animatableData: CGFloat {
        get { scale }
        set { scale = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let line = subviews.first else { return .zero }
        let size = line.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        // Scaling changes visible height, but must never change wrapping width.
        return CGSize(width: size.width, height: size.height * scale)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top,
                             proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

private struct LyricRenderer: TextRenderer {
    var progress: Double
    let enabled: Bool

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        // Sort within each row, then sweep the flattened rows without changing layout.
        let slices = layout.flatMap { line in
            line.flatMap { Array($0) }.sorted { $0.typographicBounds.rect.minX < $1.typographicBounds.rect.minX }
        }
        let count = Double(slices.count)
        let edge = min(3, max(1, count * 0.08))
        let front = progress * (max(0, count - 1) + edge)
        for (index, slice) in slices.enumerated() {
            let fill = min(1, max(0, (front - Double(index)) / edge))
            let smooth = fill * fill * (3 - 2 * fill)
            var glyphContext = context
            glyphContext.opacity *= enabled ? 0.35 + 0.65 * smooth : 1
            glyphContext.draw(slice)
        }
    }
}
