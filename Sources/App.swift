import ServiceManagement
import SwiftUI
import CoreWLAN
import SystemConfiguration

struct Sample {
    let id: String
    let label: String
    let reading: Reading
}

class Sampler {
    let client = CWWiFiClient.shared()
    let store = SCDynamicStoreCreate(nil,"SignalPeak" as CFString,nil,nil)
    var key = ""
    let queue = DispatchQueue(label:"SignalPeak.sampling")
    private var pending = false
    var active = false
    private var lastProbe = -Double.infinity
    private var generation = 0
    private var probes = ProbeWindow()
    private var gateway = ""
    private var network = ""
    private var nextLookup = 0.0

    func reset() {
        key = ""
        generation += 1
        probes = ProbeWindow()
        nextLookup = 0
    }

    private func lookup(_ name: String) -> String {
        let keys = SCDynamicStoreCopyKeyList(store,"State:/Network/Service/[^/]+/IPv4" as CFString) as? [String] ?? []
        for key in keys {
            let config = SCDynamicStoreCopyValue(store,key as CFString) as? [String:Any]
            if config?["InterfaceName"] as? String == name, let router = config?["Router"] as? String {
                return router
            }
        }
        return ""
    }

    func sample() -> Sample? {
        guard let wifi = client.interface(), let name = wifi.interfaceName,
              let channel = wifi.wlanChannel() else { reset(); return nil }
        let signal = wifi.rssiValue()
        guard (-126 ... -1).contains(signal) else { reset(); return nil }
        let noise = wifi.noiseMeasurement(), rate = wifi.transmitRate()
        let band = channel.channelBand == .band2GHz ? "2.4 GHz" : channel.channelBand == .band5GHz ? "5 GHz" : "Other band"
        let label = "\(band)  ·  Channel \(channel.channelNumber)"
        let now = ProcessInfo.processInfo.systemUptime
        let identity = name + label + (wifi.bssid() ?? "")
        if identity != network || now >= nextLookup {
            network = identity
            gateway = lookup(name)
            nextLookup = now + 5
        }
        let router = gateway
        let id = identity + "|" + router
        if key != id {
            probes = ProbeWindow()
            key = id
            generation += 1
            lastProbe = -Double.infinity
        }
        if !router.isEmpty && !pending && now - lastProbe >= (active ? 0.97 : 4.75) {
            pending = true
            lastProbe = now
            let session = generation
            DispatchQueue.global(qos:.utility).async { [self] in
                let result = Router.ping(router,interface:name)
                queue.async { [self] in
                    pending = false
                    guard session == generation else { return }
                    probes.record(result)
                }
            }
        }
        return Sample(id:id,label:label,reading:Reading(signal:signal,noise:(-126 ... -1).contains(noise) ? noise : nil,
            rate:rate > 0 ? rate : nil,probes:probes.samples))
    }
}

final class Model: ObservableObject {
    @Published var meter = Meter()
    private(set) var history = ArraySlice<(time: Double, reading: Reading)>()
    static let intervals = Refresh.choices
    @Published var interval: Int = {
        let saved = UserDefaults.standard.integer(forKey:"refreshMilliseconds")
        return Model.intervals.contains(saved) ? saved : 0
    }() {
        didSet {
            UserDefaults.standard.set(interval,forKey:"refreshMilliseconds")
            refresh()
        }
    }
    @Published var comparisonExpanded = false
    @Published var resetNotice: String?
    @Published var label = "Checking Wi-Fi…"
    @Published var style = UserDefaults.standard.integer(forKey:"style") {
        didSet { UserDefaults.standard.set(style,forKey:"style"); refresh() }
    }
    var refresh: () -> Void = {}
    var key = ""
    var current: Reading? { history.last?.reading }
    func update(_ sample: Sample?) {
        let newKey = sample?.id ?? ""
        if key != newKey {
            if meter.baseline != nil { resetNotice = "Wi-Fi changed. Set a new starting score to compare positions." }
            meter = Meter()
            history = []
        }
        key = newKey
        label = sample?.label ?? "Wi-Fi unavailable"
        if let sample {
            let now = ProcessInfo.processInfo.systemUptime
            while let first = history.first, now - first.time > 60 { history.removeFirst() }
            if history.startIndex >= 2048 { history = ArraySlice(Array(history)) }
            if meter.expire(at: now) {
                comparisonExpanded = false
                resetNotice = "Comparison ended after 10 minutes."
            }
            history.append((now,sample.reading))
            meter.record(sample.reading.score, at:now)
        }
        refresh()
    }
    func setStart() {
        resetNotice = nil
        meter.mark()
        refresh()
    }

    func endComparison() {
        meter.endComparison()
        refresh()
    }
}

private enum Trace: String, CaseIterable {
    case signal = "Signal", noise = "Noise", snr = "SNR"

    var color: Color {
        switch self {
        case .signal: return .teal
        case .noise: return .orange
        case .snr: return .purple
        }
    }
    var dash: [CGFloat] {
        switch self {
        case .signal: return []
        case .noise: return [1, 4]
        case .snr: return [6, 4]
        }
    }

    var explanation: String {
        switch self {
        case .signal: return "Wi-Fi strength. Closer to zero is better."
        case .noise: return "Background radio noise. More negative is better."
        case .snr: return "Signal strength above the noise. Higher is better."
        }
    }

    var unit: String { self == .snr ? "dB" : "dBm" }
    func value(_ reading: Reading) -> Int? {
        switch self {
        case .signal: return reading.signal
        case .noise: return reading.noise
        case .snr: return reading.snr
        }
    }
}

private struct HistoryChart: View {
    let history: ArraySlice<(time: Double, reading: Reading)>
    var body: some View {
        VStack(spacing: 4) {
            Canvas { context, size in
                guard let latest = history.last?.time else { return }
                for i in 0...4 {
                    let y = size.height * Double(i) / 4
                    var grid = Path()
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                    context.stroke(grid, with: .color(.primary.opacity(0.13)), lineWidth: 0.6)
                }
                for trace in Trace.allCases {
                    var path = Path()
                    var last: CGPoint?
                    for (time, reading) in history {
                        guard let value = trace.value(reading) else { last = nil; continue }
                        // Power ranges from -110 to -30 dBm, SNR from 0 to 80 dB.
                        let offset = trace == .snr ? 0 : 110
                        let fraction = min(1, max(0, Double(value + offset) / 80))
                        let point = CGPoint(x: size.width * (1 - (latest - time) / 60),
                                            y: size.height * (1 - fraction))
                        if last == nil { path.move(to: point) } else { path.addLine(to: point) }
                        last = point
                    }
                    context.stroke(path, with: .color(trace.color),
                                   style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round, dash: trace.dash))
                    if let last {
                        let dot = CGRect(x: last.x - 2.5, y: last.y - 2.5, width: 5, height: 5)
                        context.fill(Path(ellipseIn: dot), with: .color(trace.color))
                    }
                }
            }.frame(height: 92).padding(.horizontal, 3)
            HStack {
                Text("60s ago")
                Spacer()
                Text("Now")
            }
            .overlay {
                GeometryReader { geo in
                    ForEach(1...3, id: \.self) { i in
                        Text("−\(60 - i * 15)s")
                            .foregroundStyle(.tertiary)
                            .position(x: geo.size.width * CGFloat(i) / 4, y: geo.size.height / 2)
                    }
                }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct SettingsMenu: View {
    @ObservedObject var model: Model
    @State private var status = SMAppService.mainApp.status
    @State private var failure: String?
    @Environment(\.controlActiveState) var active

    private func changeLogin(_ enabled: Bool) {
        Task { @MainActor in
            do {
                if enabled { try SMAppService.mainApp.register() }
                else { try await SMAppService.mainApp.unregister() }
            } catch {
                failure = error.localizedDescription
            }
            status = SMAppService.mainApp.status
            if status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        }
    }

    var body: some View {
        Menu {
            Picker("Menu bar appearance", selection: $model.style) {
                Text("Icon only").tag(0)
                Text("Icon and score").tag(1)
                Text("Icon and signal").tag(2)
            }.pickerStyle(.menu)
            Menu("Refresh interval") {
                Picker("Refresh interval", selection: $model.interval) {
                    Text("Adaptive").tag(0)
                    ForEach(Model.intervals.filter { $0 > 0 }, id: \.self) { ms in
                        Text(ms == 1000 ? "1 s  (1 Hz)" : "\(ms) ms  (\(1000/ms) Hz)").tag(ms)
                    }
                }.pickerStyle(.inline)
                Divider()
                Section("Adaptive timing") {
                    Text("Background · 5 s")
                    Text("Low Power Mode in background · 10 s")
                    Text("Panel open · 500 ms")
                    Text("Comparing positions · 100 ms")
                }
                Divider()
                Text("All modes · 10 s when disconnected")
            }
            Divider()
            Toggle("Launch at login", isOn: Binding(get: { status == .enabled || status == .requiresApproval },
                                                   set: changeLogin))
            if status == .requiresApproval {
                Button("Approve in System Settings…") { SMAppService.openSystemSettingsLoginItems() }
            }
            Divider()
            Button("About SignalPeak") {
                NSApp.activate(ignoringOtherApps: true)
                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = .center
                paragraph.paragraphSpacing = 6
                let overview = NSAttributedString(string: """
                    Find the best Wi-Fi spot on your desk.
                    Adaptive mode checks more often while you compare positions and slows down in the background to save battery.
                    Your readings stay on your Mac. No accounts or analytics.
                    """, attributes: [
                        .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                        .foregroundColor: NSColor.labelColor,
                        .paragraphStyle: paragraph
                    ])
                let credits = NSMutableAttributedString(attributedString: overview)
                credits.append(NSAttributedString(string: "\nSignalPeak on GitHub", attributes: [
                    .link: "https://github.com/wusty/SignalPeak", .paragraphStyle: paragraph,
                    .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
                ]))
                NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
            }
            Button("Quit SignalPeak") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(systemName: "gearshape")
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("SignalPeak settings")
        .help("Appearance, refresh interval, launch at login and more")
        .onAppear { status = SMAppService.mainApp.status }
        .onChange(of: active) { _, _ in status = SMAppService.mainApp.status }
        .alert("Couldn’t change launch at login", isPresented: Binding(
            get: { failure != nil }, set: { if !$0 { failure = nil } }
        )) {
            Button("OK") { failure = nil }
        } message: { Text(failure ?? "") }
    }
}

struct Panel: View {
    @ObservedObject var model: Model
    var m: Meter { model.meter }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("SignalPeak").font(.headline)
                Spacer()
                Text(model.label).foregroundStyle(.secondary).font(.callout)
                SettingsMenu(model: model)
            }
            if let notice = model.resetNotice {
                HStack {
                    Text(notice)
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                    Button("Dismiss") { model.resetNotice = nil }
                }
            }
            if let r = model.current {
                HStack(spacing: 10) {
                    Text("\(m.score)").font(.system(size: 46, weight: .medium, design: .rounded))
                        .accessibilityLabel("Quality \(m.score) out of 100")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(["Critical","Poor","Fair","Good","Very good","Excellent"][m.level])
                            .font(.headline)
                        Text("Wi-Fi quality").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("Peak  \(m.best.map(String.init) ?? "—")")
                        .font(.callout).foregroundStyle(.secondary)
                        .help("Best five-second average during frequent sampling. Keep the panel open for five seconds to measure it.")
                        .accessibilityHint("Highest five-second average")
                }
                VStack(spacing: 10) {
                    HStack(spacing: 0) {
                        ForEach(Trace.allCases, id: \.self) { trace in
                            VStack(spacing: 3) {
                                HStack(spacing: 4) {
                                    Path { path in
                                        path.move(to: CGPoint(x: 0, y: 3))
                                        path.addLine(to: CGPoint(x: 18, y: 3))
                                    }.stroke(trace.color, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: trace.dash))
                                    .frame(width: 18, height: 6).accessibilityHidden(true)
                                    Text(trace.rawValue).font(.caption).foregroundStyle(.secondary)
                                }
                                Text(trace.value(r).map { "\($0) \(trace.unit)" } ?? "—")
                                    .font(.system(size: 14, weight: .medium))
                            }.frame(maxWidth: .infinity)
                            .accessibilityElement(children: .combine)
                            .accessibilityHint(trace.explanation)
                            .help(trace.explanation)
                        }
                    }
                    HistoryChart(history: model.history)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Last minute of Wi-Fi readings")
                        .accessibilityValue(Text(Trace.allCases.map { trace in
                            let values = model.history.compactMap { trace.value($0.reading) }
                            guard let low = values.min(), let high = values.max() else {
                                return "\(trace.rawValue) unavailable"
                            }
                            return "\(trace.rawValue) from \(low) to \(high) \(trace.unit)"
                        }.joined(separator: ", ")))
                }
                HStack(spacing: 0) {
                    metric("Tx rate", "Wireless link speed to the access point. Higher is better.", r.rate.map { "\(Int($0)) Mbps" })
                    Divider().opacity(0.55)
                    metric("Router ping", "Round-trip time to your router. Lower is better.", r.latency.map { String(format: "%.1f ms", $0) })
                    Divider().opacity(0.55)
                    metric("Packet loss", "Share of recent router checks without a reply. Lower is better.", r.loss.map { String(format: "%.0f%%", $0 * 100) })
                }.fixedSize(horizontal: false, vertical: true)
                Divider()
                Button {
                    model.comparisonExpanded.toggle()
                } label: {
                    HStack {
                        Label("Compare positions", systemImage: "scope")
                        Spacer()
                        if let delta = m.delta, !model.comparisonExpanded {
                            Text(String(format: "%+d pts", delta)).foregroundStyle(.secondary)
                        }
                        Image(systemName: model.comparisonExpanded ? "chevron.down" : "chevron.right")
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(model.comparisonExpanded ? "Expanded" : "Collapsed")
                if model.comparisonExpanded {
                    VStack(alignment: .leading, spacing: 8) {
                        if let start = m.baseline, let change = m.delta {
                            HStack {
                                Text("Starting score  \(start)").font(.headline)
                                Spacer()
                                Text(change == 0 ? "No change" :
                                    "\(abs(change)) \(abs(change) == 1 ? "point" : "points") \(change > 0 ? "higher" : "lower")")
                                    .font(.headline)
                                    .foregroundStyle(change < 0 ? Color.orange : Color.primary)
                            }
                            Text("Move your Mac and pause for 5 seconds at each spot. The menu bar shows the change for 10 minutes.")
                                .font(.callout).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            HStack {
                                Button("Use current score as start", action: model.setStart)
                                    .help("Replace the starting score and reset the best 5-second average.")
                                Spacer()
                                Button("End comparison") {
                                    model.endComparison()
                                    model.comparisonExpanded = false
                                }
                            }
                        } else {
                            Text("Set your starting score here, then move your Mac to see if Wi-Fi improves.")
                                .font(.callout).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button(action: model.setStart) {
                                Label("Set starting score", systemImage: "scope")
                                    .frame(maxWidth: .infinity)
                            }.buttonStyle(.bordered)
                        }
                    }
                }
            } else {
                Text("Connect to Wi-Fi to measure signal quality.").padding(.vertical)
            }
        }.monospacedDigit().padding(18).frame(width: 378)
    }

    private func metric(_ title: String, _ hint: String, _ value: String?) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value ?? "—").font(.system(size: 14, weight: .medium))
        }.frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityHint(hint)
        .help(hint)
    }
}

@main
final class App: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    static func main() {
        if CommandLine.arguments.contains("--benchmark") {
            Diagnostics.benchmark()
            return
        }
        if CommandLine.arguments.contains("--check") {
            if let sample = Sampler().sample() {
                print(sample.label, sample.reading.signal, sample.reading.score)
            } else { print("No Wi-Fi sample") }
            return
        }
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
    let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    let pop = NSPopover()
    let model = Model()
    let sampler = Sampler()
    lazy var timer = DispatchSource.makeTimerSource(queue:sampler.queue)
    func applicationDidFinishLaunching(_ notification: Notification) {
        let main = NSMenu()
        let appMenu = NSMenu()
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "Quit SignalPeak", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let windowMenu = NSMenu(title: "Window")
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = windowMenu
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = main
        pop.behavior = .transient
        pop.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(powerChanged),
            name: .NSProcessInfoPowerStateDidChange, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(sleeping), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(waking), name: NSWorkspace.didWakeNotification, object: nil)
        item.button?.target = self
        item.button?.action = #selector(toggle)
        model.refresh = { [weak self] in
            self?.schedule()
            self?.draw()
        }
        timer.setEventHandler { [self] in
            let sample = sampler.sample()
            DispatchQueue.main.async {
                if !self.asleep { self.model.update(sample) }
            }
        }
        draw()
        schedule()
        timer.resume()
    }

    @objc private func powerChanged() {
        DispatchQueue.main.async { self.schedule() }
    }

    private var measuring = false
    private var asleep = false
    private var cadence = 0
    private func schedule() {
        guard !asleep else { return }
        let active = pop.isShown || model.meter.baseline != nil
        if active != measuring {
            measuring = active
            sampler.queue.async { self.sampler.active = active }
        }
        let ms = Refresh.milliseconds(manual: model.interval, connected: model.current != nil,
                                      open: pop.isShown, comparing: model.meter.baseline != nil,
                                      lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        guard ms != cadence else { return }
        cadence = ms
        timer.schedule(deadline: .now(), repeating: .milliseconds(ms), leeway: .milliseconds(ms / 20))
    }

    func popoverDidShow(_ notification: Notification) { schedule() }
    func popoverDidClose(_ notification: Notification) {
        pop.contentViewController = nil
        schedule()
    }

    @objc private func sleeping() {
        asleep = true
        cadence = 0
        timer.schedule(deadline: .distantFuture)
        sampler.queue.async { self.sampler.reset() }
    }

    @objc private func waking() {
        asleep = false
        model.update(nil)
    }

    @objc func toggle() {
        guard let button = item.button else { return }
        if pop.isShown { pop.performClose(nil) }
        else {
            NSApp.activate(ignoringOtherApps: true)
            pop.contentViewController = NSHostingController(rootView: Panel(model: model))
            pop.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
            pop.contentViewController?.view.window?.makeKey()
        }
    }
    private lazy var icons: [NSImage] = (0...5).map { level in
        let icon = NSImage(size: NSSize(width: 19, height: 15), flipped: false) { _ in
            for i in 0..<5 {
                NSColor.black.withAlphaComponent(i < level ? 1 : 0.22).setFill()
                let bar = NSRect(x: i * 4, y: 0, width: 3, height: 3 + i * 3)
                NSBezierPath(roundedRect: bar, xRadius: 1, yRadius: 1).fill()
            }
            return true
        }
        icon.isTemplate = true
        return icon
    }
    private var lastDisplay = ""
    func draw() {
        guard let b = item.button else { return }
        let m = model.meter
        let display = "\(model.label)|\(model.style)|\(m.score)|\(m.level)|\(m.baseline ?? -1)|\(model.current?.signal ?? 0)"
        guard display != lastDisplay else { return }
        lastDisplay = display
        b.setAccessibilityLabel("SignalPeak")
        b.setAccessibilityValue(model.current == nil ? model.label : "Wi-Fi quality \(m.score) out of 100")
        b.alignment = .center
        guard let r = model.current else {
            b.imagePosition = .imageOnly
            b.image = NSImage(systemSymbolName:"wifi.slash",accessibilityDescription:model.label)
            b.title = ""
            b.toolTip = model.label
            return
        }
        if b.image !== icons[m.level] { b.image = icons[m.level] }
        // AppKit handles the image gap and outer margins. Figure spaces match
        // the font's digit width, keeping the icon anchored as numbers change.
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        b.font = font
        func digits(_ number: Int) -> String {
            let text = String(abs(number))
            return String(repeating: "\u{2007}", count: max(0, 3 - text.count)) + text
        }
        let title: String
        if let delta = m.delta {
            let sign = delta < 0 ? "−" : "+"
            title = digits(m.score) + " " + sign + String(abs(delta))
                + String(repeating: "\u{2007}", count: max(0, 3 - String(abs(delta)).count))
        } else if model.style == 1 {
            title = digits(m.score)
        } else if model.style == 2 {
            title = String(repeating: "\u{2007}", count: max(0, 3 - String(abs(r.signal)).count))
                + "−" + String(abs(r.signal))
        } else {
            title = ""
        }
        b.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        if b.title != title { b.title = title }
        b.toolTip = "SignalPeak · \(m.score)/100 · \(r.signal) dBm" +
            (m.baseline.map { " · Starting score \($0)" } ?? "")
    }
}
