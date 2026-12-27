import SwiftUI

struct ContentView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var auth = SpotifyAuth.shared
    @StateObject private var engine = LyricsSyncEngine()
    @AppStorage(SpotifyConfiguration.storageKey)
    private var clientID = SpotifyConfiguration.defaultClientID
    @State private var advancedExpanded = !SpotifyConfiguration.isValid(SpotifyConfiguration.clientID)

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    switch auth.state {
                    case .signedOut(let message):
                        signedOut(message: message)
                            .frame(maxHeight: .infinity)
                    case .connecting:
                        ProgressView("Connecting to Spotify…")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    case .authorized:
                        if case .track(let track) = engine.state {
                            trackRow(track)
                            KaraokeLyrics(content: engine.content, songID: track.id,
                                          statusMessage: engine.statusMessage)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                        } else {
                            emptyState
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        Group {
                            if showingTrack {
                                trackControls
                                    .transition(reduceMotion ? .identity : .opacity)
                            } else {
                                controls
                                    .transition(reduceMotion ? .identity : .opacity)
                            }
                        }
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: showingTrack)
                    }
                }
                .padding(24)
                .frame(minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background {
            Color.black
                .ignoresSafeArea()
        }
        .foregroundStyle(.white)
        .tint(.white)
        .preferredColorScheme(.dark)
    }

    private func playbackStatus(_ track: SpotifyTrack) -> some View {
        Text(track.clock.isPlaying ? "Playing" : "Paused")
            .font(.caption.weight(.medium))
            .foregroundStyle(.white.opacity(0.65))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .fixedSize()
    }

    private func signedOut(message: String) -> some View {
        VStack(spacing: 28) {
            Spacer(minLength: 16)
            VStack(spacing: 16) {
                VStack(spacing: 12) {
                    Capsule()
                        .fill(.white.opacity(0.27))
                        .frame(width: 108, height: 22)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(.white)
                                .frame(width: 68, height: 22)
                        }
                    Capsule()
                        .fill(.white.opacity(0.27))
                        .frame(width: 68, height: 22)
                }
                .accessibilityHidden(true)
                Text("Your music, karaoke style")
                    .font(.system(.largeTitle, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text("Connect Spotify to see live lyrics.")
                    .foregroundStyle(.white.opacity(0.65))
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 16) {
                Button(action: auth.login) {
                    Text("Log in with Spotify")
                        .foregroundStyle(.black.opacity(SpotifyConfiguration.isValid(clientID.trimmingCharacters(in: .whitespacesAndNewlines)) ? 1 : 0.6))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!SpotifyConfiguration.isValid(clientID.trimmingCharacters(in: .whitespacesAndNewlines)))
                if !message.isEmpty {
                    Label(message, systemImage: "exclamationmark.circle")
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 16)
            DisclosureGroup(isExpanded: $advancedExpanded) {
                VStack(alignment: .leading, spacing: 12) {
                    TextField("Spotify Client ID", text: $clientID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                        .frame(minHeight: 44)
                    Text("Copy the Client ID from your Spotify dashboard. Never enter your Client Secret.")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 12)
            } label: {
                Text("Advanced")
                    .frame(minHeight: 44)
            }
        }
    }

    private func trackRow(_ track: SpotifyTrack) -> some View {
        HStack(spacing: 16) {
            AsyncImage(url: track.artworkURL) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                RoundedRectangle(cornerRadius: 8)
                    .fill(.white.opacity(0.08))
                    .overlay {
                        Image(systemName: "music.note")
                            .foregroundStyle(.white.opacity(0.65))
                    }
            }
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(track.name)
                    .font(.system(.headline))
                    .lineLimit(2)
                Text(track.artist)
                    .foregroundStyle(.white.opacity(0.65))
                if dynamicTypeSize.isAccessibilitySize {
                    playbackStatus(track)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !dynamicTypeSize.isAccessibilitySize {
                playbackStatus(track)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "music.note")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.white)
                .accessibilityHidden(true)
            Text(engine.statusMessage)
                .font(.system(.title3))
                .foregroundStyle(.white.opacity(0.65))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 32)
    }

    private var delayValue: String {
        (Double(engine.delay) / 10).formatted(
            .number.precision(.fractionLength(1)).locale(Locale(identifier: "en_US"))
        ) + " s"
    }

    private var delayLabel: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Lyrics delay")
                .font(.headline)
            Text(delayValue)
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.65))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var delayStepper: some View {
        Stepper("Lyrics delay", value: $engine.delay, in: -50...50)
            .labelsHidden()
            .frame(minHeight: 44)
            .accessibilityValue(delayValue)
    }

    private var showingTrack: Bool {
        if case .authorized = auth.state, case .track = engine.state { return true }
        return false
    }

    private var trackControls: some View {
        HStack(spacing: 0) {
            Button {
                engine.delay = max(-50, engine.delay - 1)
            } label: {
                Image(systemName: "minus")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonRepeatBehavior(.enabled)
            .disabled(engine.delay <= -50)
            .accessibilityLabel("Decrease lyrics delay")
            .accessibilityValue(delayValue)

            Text(delayValue)
                .font(.body)
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Lyrics delay")
                .accessibilityValue(delayValue)

            Button {
                engine.delay = min(50, engine.delay + 1)
            } label: {
                Image(systemName: "plus")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonRepeatBehavior(.enabled)
            .disabled(engine.delay >= 50)
            .accessibilityLabel("Increase lyrics delay")
            .accessibilityValue(delayValue)

            Spacer(minLength: 0)

            Button { engine.stop() } label: {
                Image(systemName: "stop.fill")
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .accessibilityLabel("Stop")
        }
        .font(.system(size: 17))
        .buttonStyle(.borderless)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(minHeight: 52)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    delayLabel
                    Spacer(minLength: 0)
                    delayStepper
                }
                VStack(alignment: .leading, spacing: 12) {
                    delayLabel
                    delayStepper
                }
            }
            Text("If the sound arrives late, increase the delay.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
            if case .stopped = engine.state {
                Button { engine.start() } label: {
                    Text("Start")
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Button { engine.stop() } label: {
                    Text("Stop")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(20)
    }
}
