import MediaPlayer
import SwiftUI

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var note = ""

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                modeButtons
                if let error = model.errorMessage {
                    Text(error).foregroundColor(.red).font(.callout)
                }
                switch model.mode {
                case .off: offPanel
                case .transmit: transmitPanel
                case .receive: receivePanel
                }
                settingsPanel.id("settings")
                logPanel
            }
            .padding()
        }
        .onAppear {
            guard let demo = UserDefaults.standard.string(forKey: "demo") else { return }
            model.applyDemo(demo)
            if demo == "settings" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo("settings", anchor: .top) }
            }
        }
        }
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in model.userInteracted() })
    }

    // MARK: Delar

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Lavin-test").font(.largeTitle.bold())
            Text("Testapp för att mäta ljudsignal genom snö. Ersätter inte en riktig lavinsändare (t.ex. Barryvox), men är bättre än ingenting.")
                .font(.footnote)
                .foregroundColor(.secondary)
        }
    }

    private var modeButtons: some View {
        HStack(spacing: 10) {
            modeButton("Av", .off, .gray)
            modeButton("Sänd", .transmit, .red)
            modeButton("Ta emot", .receive, .blue)
        }
    }

    private func modeButton(_ title: String, _ mode: Mode, _ color: Color) -> some View {
        Button {
            model.setMode(mode)
        } label: {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(model.mode == mode ? color : color.opacity(0.15))
                .foregroundColor(model.mode == mode ? .white : color)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var offPanel: some View {
        Text("Välj Sänd på telefonen som ska grävas ner och Ta emot på telefonen som söker. Båda måste ha samma signalinställningar.")
            .font(.callout)
    }

    private var transmitPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.autoReverted {
                Text("Mottagningen stod orörd för länge, så appen gick automatiskt tillbaka till sändning.")
                    .font(.callout.bold())
                    .foregroundColor(.orange)
            }
            Text("SÄNDER").font(.system(size: 44, weight: .heavy)).foregroundColor(.red)
            Text(model.settings.label).font(.callout)
            if model.outputVolume < 0.99 {
                Text("Volymen är \(Int(model.outputVolume * 100)) %. Dra reglaget nedan till max.")
                    .foregroundColor(.orange)
                    .font(.callout.bold())
            } else {
                Text("Volym: max").foregroundColor(.green).font(.callout)
            }
            VolumeSlider().frame(height: 36)
            Text("Bluetooth-fyren är också på. Sändningen fortsätter med låst skärm och i ljudlöst läge. Lås telefonen och gräv ner den.")
                .font(.footnote)
                .foregroundColor(.secondary)
        }
    }

    private var receivePanel: some View {
        let found = model.snr >= model.threshold
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                HotColdCard(title: "LJUD",
                            value: model.audioPeak.map { String(format: "%.1f dB", $0) } ?? "–",
                            heat: Heat.fromSNR(model.audioPeak, threshold: model.threshold),
                            trend: model.audioTrend)
                HotColdCard(title: "BLUETOOTH",
                            value: model.bleRSSI.map { String(format: "%.0f dBm, %ld fyr(ar)", $0, model.bleDevices) } ?? "Ingen fyr hittad",
                            heat: Heat.fromRSSI(model.bleRSSI),
                            trend: model.bleTrend)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(String(format: "%.1f", model.snr))
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundColor(found ? .green : .primary)
                Text("dB").font(.title2)
                Spacer()
                if found {
                    Text("SIGNAL").font(.title2.bold()).foregroundColor(.green)
                }
            }
            HistoryView(values: model.history, threshold: model.threshold)
                .frame(height: 120)
            Text("Senaste 60 s. Rent brus ligger runt 11–14 dB. Gröna staplar är över gränsen.")
                .font(.caption)
                .foregroundColor(.secondary)
            HStack {
                Text(String(format: "Ljudnivå: %.0f dBFS", model.level))
                Spacer()
                if let interval = model.lastInterval {
                    let match = isMultiple(interval, of: model.settings.period)
                    Text(String(format: "Pulsintervall: %.2f s %@", interval, match ? "✓" : ""))
                        .foregroundColor(match ? .green : .primary)
                }
            }
            .font(.callout)

            if let s = model.secondsUntilRevert {
                HStack {
                    Text("Går tillbaka till sändning om \(s / 60):\(String(format: "%02ld", s % 60))\(model.isMoving ? " · rörelse" : "")")
                        .foregroundColor(s <= 15 ? .red : .secondary)
                        .font(.callout.bold())
                    Spacer()
                    Button("Jag söker") { model.userInteracted() }
                        .buttonStyle(.borderedProminent)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Spara mätning").font(.headline)
                TextField("Anteckning, t.ex. 1 m djup, 3 m bort, packad snö", text: $note)
                    .textFieldStyle(.roundedBorder)
                Button("Spara") {
                    model.saveMeasurement(note: note)
                    note = ""
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var settingsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Signal").font(.title2.bold())
            Text("Samma inställningar på båda telefonerna!").font(.footnote).foregroundColor(.orange)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(SignalSettings.presets) { preset in
                        Button(preset.name) { model.settings = preset.settings }
                            .buttonStyle(.bordered)
                            .tint(model.settings == preset.settings ? .blue : .gray)
                    }
                }
            }
            labeledSlider("Startfrekvens", value: $model.settings.startHz, range: 300...4000, step: 50, format: "%.0f Hz")
            labeledSlider("Slutfrekvens", value: $model.settings.endHz, range: 300...4000, step: 50, format: "%.0f Hz")
            labeledSlider("Svepets längd", value: $model.settings.duration, range: 0.2...2.0, step: 0.1, format: "%.1f s")
            labeledSlider("Tid mellan pulser", value: $model.settings.period, range: 1.0...6.0, step: 0.5, format: "%.1f s")

            Text("Mottagare").font(.title2.bold()).padding(.top, 8)
            labeledSlider("Gräns för signal", value: Binding(get: { Double(model.threshold) }, set: { model.threshold = Float($0) }),
                          range: 12...30, step: 0.5, format: "%.1f dB")
            Picker("Återgå till sändning", selection: $model.revertAfter) {
                Text("30 s").tag(30)
                Text("1 min").tag(60)
                Text("2 min").tag(120)
                Text("5 min").tag(300)
                Text("Av").tag(0)
            }
            .pickerStyle(.segmented)
            Text("Om telefonen i mottagarläge varken rörs vid eller rör sig växlar den själv till sändning, ifall du själv skulle bli begravd. Rörelsesensorn räknar att bära telefonen som aktivitet.")
                .font(.footnote)
                .foregroundColor(.secondary)
        }
    }

    private var logPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Mätlogg").font(.title2.bold())
                Spacer()
                if !model.log.isEmpty {
                    ShareLink(item: model.csv) { Label("Dela CSV", systemImage: "square.and.arrow.up") }
                }
            }
            if model.log.isEmpty {
                Text("Inga sparade mätningar ännu.").foregroundColor(.secondary).font(.callout)
            }
            ForEach(model.log) { e in
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.1f dB nu, %.1f dB max (10 s)", e.snrNow, e.snrMax10s)).font(.callout.bold())
                    if !e.note.isEmpty { Text(e.note).font(.callout) }
                    Text("\(e.date.formatted(date: .omitted, time: .standard)) · \(e.signal)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Divider()
            }
            if !model.log.isEmpty {
                Button("Rensa logg", role: .destructive) { model.clearLog() }
            }
        }
    }

    // MARK: Hjälpare

    private func labeledSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, format: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: format, value.wrappedValue)).monospacedDigit()
            }
            .font(.callout)
            Slider(value: value, in: range, step: step)
        }
    }

    private func isMultiple(_ interval: Double, of period: Double) -> Bool {
        guard period > 0 else { return false }
        let k = (interval / period).rounded()
        return k >= 1 && abs(interval - k * period) < 0.1
    }
}

/// Stapeldiagram över signalstyrkan.
struct HistoryView: View {
    let values: [Float]
    let threshold: Float

    var body: some View {
        Canvas { ctx, size in
            let maxDB: Float = 40
            let barWidth = size.width / CGFloat(AppModel.historyLength)
            for (i, v) in values.enumerated() {
                let h = CGFloat(min(max(v, 0), maxDB) / maxDB) * size.height
                let rect = CGRect(x: CGFloat(i) * barWidth, y: size.height - h, width: max(barWidth - 0.5, 0.5), height: h)
                ctx.fill(Path(rect), with: .color(v >= threshold ? .green : .gray.opacity(0.6)))
            }
            let y = size.height - CGFloat(min(threshold, maxDB) / maxDB) * size.height
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: size.width, y: y))
            ctx.stroke(line, with: .color(.orange), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        .background(Color.gray.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// Systemets volymreglage. Appar får inte höja volymen själva, men användaren kan dra här.
struct VolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        MPVolumeView(frame: .zero)
    }
    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}
