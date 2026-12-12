import AVFoundation

/// Spelar svepet i en oändlig slinga: svep + tystnad = en period.
/// Kategorin .playback gör att ljudet spelas även i ljudlöst läge och med låst skärm
/// (kräver bakgrundsläget "audio" i Info.plist).
final class Transmitter {
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?

    func start(settings: SignalSettings) throws {
        stop()
        let s = settings.normalized()

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [])
        try session.setActive(true)

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let hwRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let sampleRate = hwRate > 0 ? hwRate : 48_000
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else {
            throw NSError(domain: "Transmitter", code: 1, userInfo: [NSLocalizedDescriptionKey: "Kunde inte skapa ljudformat"])
        }

        let chirp = s.chirp(sampleRate: sampleRate, amplitude: 0.98)
        let periodFrames = Int(s.period * sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(periodFrames)),
              let channel = buffer.floatChannelData?[0] else {
            throw NSError(domain: "Transmitter", code: 2, userInfo: [NSLocalizedDescriptionKey: "Kunde inte skapa ljudbuffert"])
        }
        buffer.frameLength = AVAudioFrameCount(periodFrames)
        for i in 0..<periodFrames {
            channel[i] = i < chirp.count ? chirp[i] : 0
        }

        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 1.0
        player.volume = 1.0

        try engine.start()
        player.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        player.play()

        self.engine = engine
        self.player = player
    }

    func stop() {
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
    }

    var isRunning: Bool { engine?.isRunning ?? false }
}
