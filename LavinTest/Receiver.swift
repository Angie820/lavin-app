import AVFoundation

/// Lyssnar på mikrofonen och kör matched filter fyra gånger per sekund.
final class Receiver {
    struct Reading {
        let snrDB: Float
        let levelDB: Float
        /// Tidpunkt (sekunder sedan start) för korrelationstoppen i detta fönster.
        let peakTime: Double
    }

    /// Anropas på huvudtråden.
    var onReading: ((Reading) -> Void)?

    private var engine: AVAudioEngine?
    private let queue = DispatchQueue(label: "lavin.receiver.dsp", qos: .userInitiated)
    // Följande används bara på `queue`.
    private var filter: MatchedFilter?
    private var pending: [Float] = []
    private var consumed = 0
    private var sampleRate: Double = 48_000

    func start(settings: SignalSettings) throws {
        stop()
        let s = settings.normalized()

        let session = AVAudioSession.sharedInstance()
        // .measurement stänger av iOS automatiska volymreglering och brusreducering.
        try session.setCategory(.record, mode: .measurement, options: [])
        try session.setActive(true)

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw NSError(domain: "Receiver", code: 1, userInfo: [NSLocalizedDescriptionKey: "Ingen mikrofon tillgänglig"])
        }
        let rate = format.sampleRate
        guard let mf = MatchedFilter(template: s.chirp(sampleRate: rate), hop: Int(0.25 * rate)) else {
            throw NSError(domain: "Receiver", code: 2, userInfo: [NSLocalizedDescriptionKey: "Kunde inte skapa filter"])
        }
        queue.sync {
            self.filter = mf
            self.pending.removeAll(keepingCapacity: true)
            self.consumed = 0
            self.sampleRate = rate
        }

        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            guard let ch = buffer.floatChannelData?[0] else { return }
            let samples = Array(UnsafeBufferPointer(start: ch, count: Int(buffer.frameLength)))
            self?.queue.async { self?.ingest(samples) }
        }
        try engine.start()
        self.engine = engine
    }

    func stop() {
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
        queue.sync {
            self.filter = nil
            self.pending.removeAll()
        }
    }

    private func ingest(_ samples: [Float]) {
        guard let f = filter else { return }
        pending.append(contentsOf: samples)
        while pending.count >= f.windowLength {
            let r = pending.withUnsafeBufferPointer { f.process($0.baseAddress!) }
            let reading = Reading(snrDB: r.snrDB,
                                  levelDB: r.levelDB,
                                  peakTime: Double(consumed + r.peakLag) / sampleRate)
            pending.removeFirst(f.hop)
            consumed += f.hop
            DispatchQueue.main.async { [weak self] in self?.onReading?(reading) }
        }
    }
}
