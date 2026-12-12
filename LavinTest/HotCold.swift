import SwiftUI

/// "Tampen brenner": översätter en signalstyrka till kallt/varmt och en trend.
enum Heat: Int, Comparable {
    case none, iceCold, cold, lukewarm, warm, burning

    static func < (a: Heat, b: Heat) -> Bool { a.rawValue < b.rawValue }

    var text: String {
        switch self {
        case .none: return "Ingen signal"
        case .iceCold: return "Iskallt"
        case .cold: return "Kallt"
        case .lukewarm: return "Ljummet"
        case .warm: return "Varmt"
        case .burning: return "Det bränns!"
        }
    }

    var color: Color {
        switch self {
        case .none: return .gray
        case .iceCold: return .blue
        case .cold: return .cyan
        case .lukewarm: return .yellow
        case .warm: return .orange
        case .burning: return .red
        }
    }

    /// Bluetooth-RSSI i dBm. Gränserna är gissningar och ska justeras efter tester i snö.
    static func fromRSSI(_ rssi: Double?) -> Heat {
        guard let r = rssi else { return .none }
        switch r {
        case ..<(-95): return .iceCold
        case ..<(-85): return .cold
        case ..<(-75): return .lukewarm
        case ..<(-62): return .warm
        default: return .burning
        }
    }

    /// Ljudets matched filter-värde i dB, relativt gränsen för "signal hittad".
    static func fromSNR(_ snr: Float?, threshold: Float) -> Heat {
        guard let s = snr else { return .none }
        let over = s - threshold
        switch over {
        case ..<(-3): return .iceCold
        case ..<0: return .cold
        case ..<6: return .lukewarm
        case ..<12: return .warm
        default: return .burning
        }
    }
}

enum Trend {
    case warmer, colder, same, unknown

    var text: String {
        switch self {
        case .warmer: return "Varmare ↑"
        case .colder: return "Kallare ↓"
        case .same: return "Oförändrat"
        case .unknown: return ""
        }
    }

    var color: Color {
        switch self {
        case .warmer: return .red
        case .colder: return .blue
        default: return .secondary
        }
    }

    static func from(now: Double?, before: Double?, margin: Double) -> Trend {
        guard let n = now, let b = before else { return .unknown }
        if n > b + margin { return .warmer }
        if n < b - margin { return .colder }
        return .same
    }
}

struct HotColdCard: View {
    let title: String
    let value: String
    let heat: Heat
    let trend: Trend

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.bold()).foregroundColor(.secondary)
            Text(heat.text).font(.title2.weight(.heavy)).foregroundColor(heat.color)
            Text(trend.text).font(.headline).foregroundColor(trend.color)
            Text(value).font(.caption).monospacedDigit().foregroundColor(.secondary)
            HStack(spacing: 3) {
                ForEach(1...5, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(heat.rawValue >= i ? heat.color : Color.gray.opacity(0.2))
                        .frame(height: 8)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(heat.color.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
