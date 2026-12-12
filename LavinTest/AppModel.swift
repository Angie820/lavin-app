import AVFoundation
import CoreMotion
import SwiftUI
import UIKit

enum Mode: String {
    case off, transmit, receive
}

struct LogEntry: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let signal: String
    let snrNow: Float
    let snrMax10s: Float
    let levelDB: Float
    var bleRSSI: Double?
    let note: String
}

/// Håller appens tillstånd. Används bara från huvudtråden.
final class AppModel: ObservableObject {
    @Published private(set) var mode: Mode = .off
    @Published var settings: SignalSettings {
        didSet {
            let n = settings.normalized()
            if n != settings { settings = n }
            save(settings, key: "settings")
            if oldValue != settings { scheduleRestart() }
        }
    }
    /// Sekunder utan interaktion i mottagarläge innan appen går tillbaka till sändning. 0 = av.
    @Published var revertAfter: Int {
        didSet { UserDefaults.standard.set(revertAfter, forKey: "revertAfter"); lastInteraction = Date() }
    }
    /// Gräns i dB för "signal hittad".
    @Published var threshold: Float {
        didSet { UserDefaults.standard.set(threshold, forKey: "threshold") }
    }

    @Published private(set) var snr: Float = 0
    @Published private(set) var level: Float = -120
    @Published private(set) var history: [Float] = []
    @Published private(set) var lastInterval: Double?
    @Published private(set) var secondsUntilRevert: Int?
    @Published private(set) var outputVolume: Float = AVAudioSession.sharedInstance().outputVolume
    @Published private(set) var autoReverted = false
    @Published var errorMessage: String?

    // "Tampen brenner"
    @Published private(set) var audioPeak: Float?
    @Published private(set) var audioTrend: Trend = .unknown
    @Published private(set) var bleRSSI: Double?
    @Published private(set) var bleTrend: Trend = .unknown
    @Published private(set) var bleDevices = 0
    @Published private(set) var isMoving = false
    @Published private(set) var log: [LogEntry] {
        didSet { save(log, key: "log") }
    }

    static let historyLength = 240 // 60 s med 4 mätningar per sekund

    private let tx = Transmitter()
    private let rx = Receiver()
    private let advertiser = BeaconAdvertiser()
    private let scanner = BeaconScanner()
    private let motion = CMMotionManager()
    private var lastMotion = Date.distantPast
    private var rssiSamples: [UUID: [(time: Date, rssi: Double)]] = [:]
    private var lastInteraction = Date()
    private var lastDetection: Double?
    private var timer: Timer?
    private var restartWork: DispatchWorkItem?
    private var volumeObservation: NSKeyValueObservation?
    private var observers: [NSObjectProtocol] = []
    private var isDemo = false

    init() {
        let d = UserDefaults.standard
        settings = Self.load(SignalSettings.self, key: "settings") ?? .standard
        revertAfter = d.object(forKey: "revertAfter") as? Int ?? 120
        threshold = d.object(forKey: "threshold") as? Float ?? 16
        log = Self.load([LogEntry].self, key: "log") ?? []

        rx.onReading = { [weak self] r in self?.handle(r) }
        scanner.onRSSI = { [weak self] id, rssi in self?.handleRSSI(id, rssi) }

        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }

        volumeObservation = AVAudioSession.sharedInstance().observe(\.outputVolume, options: [.new]) { [weak self] _, change in
            let v = change.newValue ?? 0
            DispatchQueue.main.async { self?.outputVolume = v }
        }

        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            self?.restartNow()
        })
        observers.append(nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            self?.restartNow()
        })
        observers.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleRestart()
        })
    }

    // MARK: Lägen

    func setMode(_ newMode: Mode) {
        restartWork?.cancel()
        tx.stop()
        rx.stop()
        mode = newMode
        errorMessage = nil
        lastInteraction = Date()
        lastDetection = nil
        lastInterval = nil
        secondsUntilRevert = nil
        if newMode != .transmit { autoReverted = false }
        UIApplication.shared.isIdleTimerDisabled = (newMode == .receive)
        audioPeak = nil
        audioTrend = .unknown
        bleRSSI = nil
        bleTrend = .unknown
        bleDevices = 0
        rssiSamples.removeAll()

        // Bluetooth-fyren är på hela tiden i sändläge (även i bakgrunden). I mottagarläge
        // letar telefonen i stället efter andras fyrar.
        if newMode == .transmit { advertiser.start() } else { advertiser.stop() }
        if newMode == .receive { scanner.start(); startMotion() } else { scanner.stop(); stopMotion() }

        switch newMode {
        case .off:
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        case .transmit:
            do {
                try tx.start(settings: settings)
            } catch {
                fail("Kunde inte starta sändning: \(error.localizedDescription)")
            }
        case .receive:
            history.removeAll()
            snr = 0
            requestMicrophone { [weak self] granted in
                guard let self, self.mode == .receive else { return }
                guard granted else {
                    self.fail("Appen behöver tillgång till mikrofonen. Slå på det under Inställningar > Lavin-test.")
                    return
                }
                do {
                    try self.rx.start(settings: self.settings)
                } catch {
                    self.fail("Kunde inte starta mottagning: \(error.localizedDescription)")
                }
            }
        }
    }

    func userInteracted() {
        lastInteraction = Date()
    }

    func saveMeasurement(note: String) {
        let recent = history.suffix(40)
        log.insert(LogEntry(date: Date(),
                            signal: settings.label,
                            snrNow: snr,
                            snrMax10s: recent.max() ?? snr,
                            levelDB: level,
                            bleRSSI: bleRSSI,
                            note: note), at: 0)
    }

    func clearLog() { log.removeAll() }

    /// Visar appen med påhittade värden, bara för skärmdumpar (startas med `-demo <läge>`).
    func applyDemo(_ name: String) {
        guard ["transmit", "receive", "settings"].contains(name) else { return }
        isDemo = true
        if name == "transmit" {
            mode = .transmit
            outputVolume = 0.6
            return
        }
        mode = .receive
        history = (0..<Self.historyLength).map { i in
            let noise = 11 + Float((i * 7919) % 23) / 10
            let progress = Float(i) / Float(Self.historyLength)
            return i % 12 == 5 ? 14 + progress * 14 : noise
        }
        snr = 27.6
        level = -54
        lastInterval = 3.0
        audioPeak = 27.6
        audioTrend = .warmer
        bleRSSI = -68
        bleTrend = .warmer
        bleDevices = 1
        secondsUntilRevert = 97
        isMoving = true
        log = [
            LogEntry(date: Date(), signal: settings.label, snrNow: 27.6, snrMax10s: 28.1, levelDB: -54, bleRSSI: -68, note: "1 m djup, rakt ovanför, packad snö"),
            LogEntry(date: Date().addingTimeInterval(-300), signal: settings.label, snrNow: 18.2, snrMax10s: 19.4, levelDB: -51, bleRSSI: -84, note: "1 m djup, 5 m bort"),
        ]
    }

    var csv: String {
        let f = ISO8601DateFormatter()
        var rows = ["tid;signal;snr_nu_dB;snr_max_10s_dB;ljudniva_dBFS;bluetooth_rssi_dBm;anteckning"]
        for e in log.reversed() {
            let note = e.note.replacingOccurrences(of: ";", with: ",")
            let ble = e.bleRSSI.map { String(format: "%.0f", $0) } ?? ""
            rows.append(String(format: "%@;%@;%.1f;%.1f;%.1f;%@;%@", f.string(from: e.date), e.signal, e.snrNow, e.snrMax10s, e.levelDB, ble, note))
        }
        return rows.joined(separator: "\n")
    }

    // MARK: Internt

    private func handle(_ r: Receiver.Reading) {
        guard mode == .receive else { return }
        snr = r.snrDB
        level = r.levelDB
        history.append(r.snrDB)
        if history.count > Self.historyLength { history.removeFirst(history.count - Self.historyLength) }

        if r.snrDB >= threshold {
            if let last = lastDetection {
                let d = r.peakTime - last
                if d > 0.5 {
                    lastInterval = d
                    lastDetection = r.peakTime
                }
            } else {
                lastDetection = r.peakTime
            }
        }
    }

    private func handleRSSI(_ id: UUID, _ rssi: Int) {
        guard mode == .receive else { return }
        let now = Date()
        var list = rssiSamples[id] ?? []
        list.append((now, Double(rssi)))
        list.removeAll { now.timeIntervalSince($0.time) > 10 }
        rssiSamples[id] = list
    }

    /// Räknar fram varmt/kallt och trend för ljud och Bluetooth. Körs två gånger per sekund.
    private func updateHotCold() {
        guard mode == .receive else { return }

        // Ljud: starkaste värdet under en pulsperiod, jämfört med perioden innan.
        let n = max(4, Int((settings.period * 4).rounded()))
        let recent = history.suffix(n)
        let before = history.dropLast(n).suffix(n)
        audioPeak = recent.max()
        audioTrend = Trend.from(now: recent.max().map { Double($0) },
                                before: before.count == n ? before.max().map { Double($0) } : nil,
                                margin: 3)

        // Bluetooth: medel av senaste 2 s jämfört med 2–4 s sedan, för den starkaste fyren.
        let now = Date()
        func mean(_ xs: [(time: Date, rssi: Double)], from: Double, to: Double) -> Double? {
            let v = xs.filter { let a = now.timeIntervalSince($0.time); return a >= from && a < to }.map { $0.rssi }
            return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
        }
        var best: (now: Double, before: Double?)?
        var active = 0
        for (_, list) in rssiSamples {
            guard let m = mean(list, from: 0, to: 2) else { continue }
            active += 1
            if best == nil || m > best!.now { best = (m, mean(list, from: 2, to: 4)) }
        }
        bleDevices = active
        bleRSSI = best?.now
        bleTrend = Trend.from(now: best?.now, before: best?.before, margin: 3)
    }

    /// Rörelse räknas som aktivitet: en sökande som bär telefonen nollställer nedräkningen,
    /// men en telefon som ligger helt still (t.ex. begravd) växlar till sändning.
    private func startMotion() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 0.1
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let d = data else { return }
            let a = d.userAcceleration
            let r = d.rotationRate
            let acc = sqrt(a.x * a.x + a.y * a.y + a.z * a.z)        // g
            let rot = sqrt(r.x * r.x + r.y * r.y + r.z * r.z)        // rad/s
            if acc > 0.08 || rot > 0.5 {
                self.lastMotion = Date()
                self.userInteracted()
            }
        }
    }

    private func stopMotion() {
        if motion.isDeviceMotionActive { motion.stopDeviceMotionUpdates() }
        isMoving = false
    }

    private func tick() {
        if isDemo { return }
        updateHotCold()
        let moving = mode == .receive && Date().timeIntervalSince(lastMotion) < 2
        if moving != isMoving { isMoving = moving }
        guard mode == .receive, revertAfter > 0 else {
            if secondsUntilRevert != nil { secondsUntilRevert = nil }
            return
        }
        let remaining = Double(revertAfter) - Date().timeIntervalSince(lastInteraction)
        if remaining <= 0 {
            setMode(.transmit)
            autoReverted = true
        } else {
            secondsUntilRevert = Int(remaining.rounded(.up))
        }
    }

    private func scheduleRestart() {
        restartWork?.cancel()
        guard mode != .off else { return }
        let work = DispatchWorkItem { [weak self] in self?.restartNow() }
        restartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    private func restartNow() {
        guard mode != .off else { return }
        let reverted = autoReverted
        let last = lastInteraction
        setMode(mode)
        autoReverted = reverted
        lastInteraction = last
    }

    private func fail(_ message: String) {
        tx.stop()
        rx.stop()
        advertiser.stop()
        scanner.stop()
        stopMotion()
        mode = .off
        errorMessage = message
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func requestMicrophone(_ completion: @escaping (Bool) -> Void) {
        let done: (Bool) -> Void = { ok in DispatchQueue.main.async { completion(ok) } }
        if #available(iOS 17.0, *) {
            AVAudioApplication.requestRecordPermission(completionHandler: done)
        } else {
            AVAudioSession.sharedInstance().requestRecordPermission(done)
        }
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
