import AVFoundation
import Combine

@MainActor
final class BackgroundAudio {
    private var engine: AVAudioEngine?
    private var observers: Set<AnyCancellable> = []

    func start(onFailure: @escaping () -> Void) throws {
        try play()
        let center = NotificationCenter.default
        center.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let self, let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                      let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
                if type == .began {
                    self.engine?.stop()
                    self.engine = nil
                } else if type == .ended {
                    do { try self.play() } catch { onFailure() }
                }
            }.store(in: &observers)

        center.publisher(for: AVAudioSession.mediaServicesWereResetNotification)
            .merge(with: center.publisher(for: .AVAudioEngineConfigurationChange))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let self else { return }
                if notification.name == .AVAudioEngineConfigurationChange {
                    guard let source = notification.object as? AVAudioEngine,
                          source === self.engine else { return }
                }
                do { try self.play() } catch { onFailure() }
            }.store(in: &observers)
    }

    private func play() throws {
        engine?.stop()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, options: [.mixWithOthers])
        try session.setActive(true)

        // ponytail: silent audio is best effort. iOS can still suspend this personal app.
        let graph = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100)!
        buffer.frameLength = buffer.frameCapacity
        buffer.floatChannelData![0].initialize(repeating: 0, count: Int(buffer.frameLength))
        graph.attach(player)
        graph.connect(player, to: graph.mainMixerNode, format: format)
        player.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        try graph.start()
        player.play()
        engine = graph
    }

    func stop() {
        observers.removeAll()
        engine?.stop()
        engine = nil
        try? AVAudioSession.sharedInstance().setActive(false)
    }
}
