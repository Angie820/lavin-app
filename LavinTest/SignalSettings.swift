import Foundation

/// Beskriver den kodade signalen (ett linjärt frekvenssvep, "chirp") som sänds i pulser.
/// Sändare och mottagare MÅSTE använda samma inställningar.
struct SignalSettings: Codable, Equatable {
    var startHz: Double
    var endHz: Double
    /// Svepets längd i sekunder.
    var duration: Double
    /// Tid mellan pulsernas start i sekunder.
    var period: Double

    static let standard = SignalSettings(startHz: 800, endHz: 1600, duration: 1.0, period: 3.0)

    struct Preset: Identifiable {
        let name: String
        let settings: SignalSettings
        var id: String { name }
    }

    static let presets: [Preset] = [
        Preset(name: "A  500–1000 Hz", settings: SignalSettings(startHz: 500, endHz: 1000, duration: 1.0, period: 3.0)),
        Preset(name: "B  800–1600 Hz", settings: SignalSettings(startHz: 800, endHz: 1600, duration: 1.0, period: 3.0)),
        Preset(name: "C  1000–2000 Hz", settings: SignalSettings(startHz: 1000, endHz: 2000, duration: 1.0, period: 3.0)),
        Preset(name: "D  500–2000 Hz", settings: SignalSettings(startHz: 500, endHz: 2000, duration: 1.0, period: 3.0)),
    ]

    var label: String {
        String(format: "%.0f–%.0f Hz, %.1f s svep var %.1f s", startHz, endHz, duration, period)
    }

    /// Ser till att perioden alltid är längre än svepet.
    func normalized() -> SignalSettings {
        var s = self
        s.duration = min(max(s.duration, 0.2), 2.0)
        s.period = max(s.period, s.duration + 0.2)
        return s
    }

    /// Genererar själva svepet. Kort mjuk in- och uttoning (10 ms) för att undvika klick.
    func chirp(sampleRate: Double, amplitude: Float = 1.0) -> [Float] {
        let n = max(1, Int(duration * sampleRate))
        let k = (endHz - startHz) / duration
        let taper = max(1, Int(0.01 * sampleRate))
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sampleRate
            var v = sin(2 * Double.pi * (startHz * t + 0.5 * k * t * t))
            if i < taper { v *= Double(i) / Double(taper) }
            if i >= n - taper { v *= Double(n - 1 - i) / Double(taper) }
            out[i] = Float(v) * amplitude
        }
        return out
    }
}
