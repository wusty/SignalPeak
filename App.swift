import SwiftUI
import CoreWLAN
import SystemConfiguration

func run(_ path: String, _ args: [String]) -> (Int32,String) {
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath:path)
    process.arguments = args
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return (-1,"") }
    let output = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus,String(decoding:output,as:UTF8.self))
}

// Only probe the gateway when macOS routes it over Wi-Fi.
func probe(_ router: String, interface: String) -> Double? {
    guard run("/sbin/route",["-n","get",router]).1.contains("interface: " + interface + "\n") else { return nil }
    let result = run("/sbin/ping",["-n","-c","1","-W","750","-t","1",router])
    guard result.0 == 0, let part = result.1.components(separatedBy:"time=").dropFirst().first,
          let value = part.split(separator:" ").first else { return nil }
    return Double(value)
}

struct Sample {
    let id: String
    let label: String
    let reading: Reading
}

class Sampler {
    let client = CWWiFiClient.shared()
    let store = SCDynamicStoreCreate(nil,"WiFiPace" as CFString,nil,nil)
    var key = ""
    let queue = DispatchQueue(label:"WiFiPace.sampling")
    private var pending = false
    private var nextProbe = 0.0
    private var generation = 0
    var probes = [Double?]()
    func sample() -> Sample? {
        guard let wifi = client.interface(), let name = wifi.interfaceName,
              let channel = wifi.wlanChannel() else { key = ""; return nil }
        let signal = wifi.rssiValue()
        guard signal < 0 else { key = ""; return nil }
        let noise = wifi.noiseMeasurement(), rate = wifi.transmitRate()
        let keys = SCDynamicStoreCopyKeyList(store,"State:/Network/Service/[^/]+/IPv4" as CFString) as? [String] ?? []
        let router = keys.compactMap { key -> String? in
            let config = SCDynamicStoreCopyValue(store,key as CFString) as? [String:Any]
            guard config?["InterfaceName"] as? String == name else { return nil }
            return config?["Router"] as? String
        }.first ?? ""
        let band = channel.channelBand == .band2GHz ? "2.4 GHz" : channel.channelBand == .band5GHz ? "5 GHz" : "Other band"
        let label = "\(band)  ·  Channel \(channel.channelNumber)"
        let id = label + router + (wifi.bssid() ?? "")
        if key != id {
            probes = []
            key = id
            generation += 1
            nextProbe = 0
        }
        let now = ProcessInfo.processInfo.systemUptime
        if !router.isEmpty && !pending && now >= nextProbe {
            pending = true
            nextProbe = now + 0.97
            let session = generation
            DispatchQueue.global(qos:.utility).async { [self] in
                let result = probe(router,interface:name)
                queue.async { [self] in
                    pending = false
                    guard session == generation else { return }
                    probes = Array((probes + [result]).suffix(10))
                }
            }
        }
        // A gateway that never responds may be blocking ICMP.
        let usable = probes.contains(where: { $0 != nil })
        return Sample(id:id,label:label,reading:Reading(signal:signal,noise:noise < signal ? noise : nil,
            rate:rate > 0 ? rate : nil,probes:usable ? probes : []))
    }
}

final class Model: ObservableObject {
    @Published var meter = Meter()
    @Published var history = [(time: Double, reading: Reading)]()
    static let intervals = [1000,500,250,100,50]
    @Published var interval: Int = {
        let saved = UserDefaults.standard.integer(forKey:"refreshMilliseconds")
        return Model.intervals.contains(saved) ? saved : 1000
    }() {
        didSet {
            UserDefaults.standard.set(interval,forKey:"refreshMilliseconds")
            reschedule(interval)
        }
    }
    var reschedule: (Int) -> Void = { _ in }
    @Published var label = "Checking Wi-Fi…"
    @Published var style = UserDefaults.standard.integer(forKey:"style") {
        didSet { UserDefaults.standard.set(style,forKey:"style"); refresh() }
    }
    var refresh: () -> Void = {}
    var key = ""
    var current: Reading? { history.last?.reading }
    func update(_ sample: Sample?) {
        if key != sample?.id {
            meter = Meter()
            history = []
        }
        key = sample?.id ?? ""
        label = sample?.label ?? "Wi-Fi unavailable"
        if let sample {
            let now = ProcessInfo.processInfo.systemUptime
            history.removeAll { now - $0.time > 60 }
            history.append((now,sample.reading))
            meter.record(sample.reading.score, at:now)
        }
        refresh()
    }
    func position() {
        if meter.baseline == nil { meter.mark() }
        else { meter.baseline = nil }
        refresh()
    }
}

struct Panel: View {
    @ObservedObject var model: Model
    var m: Meter { model.meter }
    var body: some View {
        VStack(spacing:14) {
            HStack {
                Text("WiFiPace").font(.headline)
                Spacer()
                Text(model.label).foregroundStyle(.secondary)
            }
            if let r = model.current {
                HStack(alignment:.firstTextBaseline) {
                    Text("\(m.score)").font(.system(size:48,weight:.medium,design:.rounded))
                    Text(["Critical","Poor","Fair","Good","Very good","Excellent"][m.level])
                    Spacer()
                    if let d = m.delta {
                        Text(String(format:"%+d pts",d)).foregroundStyle(d < 0 ? Color.orange : Color.teal)
                    } else if let best = m.best { Text("Best 5s  \(best)") }
                }
                HStack {
                    Text("Signal").foregroundStyle(.teal)
                    Text("Noise").foregroundStyle(.orange)
                    Text("SNR").foregroundStyle(.purple)
                    Spacer()
                    Text("60s").foregroundStyle(.secondary)
                }.font(.caption)
                Canvas { context,size in
                    // Signal and noise use -100…0 dBm. SNR uses 0…100 dB.
                    func line(_ color: Color,_ value: (Reading)->Int?) {
                        var path = Path(), start = true
                        guard let latest = model.history.last?.time else { return }
                        for (time,item) in model.history {
                            guard let n = value(item) else { start = true; continue }
                            let p = CGPoint(x:size.width*(1-(latest-time)/60),y:size.height*(1-Double(n)/100))
                            if start { path.move(to:p) } else { path.addLine(to:p) }
                            start = false
                        }
                        context.stroke(path,with:.color(color),lineWidth:2)
                    }
                    line(.teal) { 100+$0.signal }
                    line(.orange) { $0.noise.map { 100+$0 } }
                    line(.purple) { $0.snr }
                }.frame(height:92).background(.primary.opacity(0.05)).clipShape(RoundedRectangle(cornerRadius:8))
                Grid(horizontalSpacing:16,verticalSpacing:12) {
                    GridRow {
                        metric("Signal","\(r.signal) dBm")
                        metric("Noise",r.noise.map { "\($0) dBm" })
                        metric("SNR",r.snr.map { "\($0) dB" })
                    }
                    GridRow {
                        metric("Tx rate",r.rate.map { "\(Int($0)) Mbps" })
                        metric("Router",r.latency.map { String(format:"%.1f ms",$0) })
                        metric("Loss",r.loss.map { String(format:"%.0f%%",$0*100) })
                    }
                }
                if let b = m.baseline {
                    Text("Baseline  \(b)     ·     Best 5s  \(m.best.map(String.init) ?? "—")")
                }
                HStack {
                    Button(m.baseline == nil ? "Start positioning" : "End positioning") { model.position() }.buttonStyle(.borderedProminent)
                    if m.baseline != nil { Button("Reset baseline") { model.meter.mark(); model.refresh() } }
                }
            } else {
                Text("Connect to Wi-Fi to measure signal quality.").padding(.vertical)
            }
            Divider()
            HStack {
                Text("Signal refresh")
                Spacer()
                Picker("Signal refresh", selection:$model.interval) {
                    ForEach(Model.intervals,id: \.self) { ms in
                        Text(ms == 1000 ? "1 s  (1 Hz)" : "\(ms) ms  (\(1000/ms) Hz)").tag(ms)
                    }
                }.labelsHidden().frame(width:150)
            }.help("How often to query macOS. Router checks run about once per second.")
            HStack {
                Picker("Menu bar",selection:$model.style) {
                    Text("Icon").tag(0)
                    Text("Score").tag(1)
                    Text("Signal").tag(2)
                }.frame(width:180)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }.monospacedDigit().padding(20).frame(width:350)
    }
    func metric(_ title:String,_ value:String?) -> some View {
        VStack {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value ?? "—").bold()
        }.frame(maxWidth:.infinity)
    }
}

@main
final class App: NSObject, NSApplicationDelegate {
    static func main() {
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
        pop.behavior = .transient
        pop.contentViewController = NSHostingController(rootView:Panel(model:model))
        item.button?.target = self
        item.button?.action = #selector(toggle)
        model.refresh = { [weak self] in self?.draw() }
        draw()
        model.reschedule = { [weak self] milliseconds in
            self?.timer.schedule(deadline:.now(),repeating:.milliseconds(milliseconds))
        }
        model.reschedule(model.interval)
        timer.setEventHandler { [self] in
            let sample = sampler.sample()
            DispatchQueue.main.async { self.model.update(sample) }
        }
        timer.resume()
    }
    @objc func toggle() {
        guard let button = item.button else { return }
        if pop.isShown { pop.performClose(nil) }
        else { pop.show(relativeTo:button.bounds,of:button,preferredEdge:.minY) }
    }
    func draw() {
        guard let b = item.button else { return }
        let m = model.meter
        b.imagePosition = .imageLeading
        b.font = .monospacedDigitSystemFont(ofSize:13,weight:.medium)
        b.alphaValue = 1
        guard let r = model.current else {
            b.image = NSImage(systemSymbolName:"wifi.slash",accessibilityDescription:model.label)
            b.title = ""
            b.toolTip = model.label
            return
        }
        let icon = NSImage(size:NSSize(width:20,height:16),flipped:false) { _ in
            for i in 0..<5 {
                NSColor.black.withAlphaComponent(i < max(1,m.level) ? 1 : 0.22).setFill()
                NSBezierPath(roundedRect:NSRect(x:i*4,y:1,width:3,height:3+i*3),xRadius:1,yRadius:1).fill()
            }
            return true
        }
        icon.isTemplate = true
        b.image = icon
        if m.level == 1 { b.alphaValue = Int(Date().timeIntervalSince1970)%2 == 0 ? 1 : 0.65 }
        var title = model.style == 1 ? " \(m.score)" : model.style == 2 ? " \(r.signal) dBm" : ""
        if let d = m.delta {
            title = " \(m.score) " + (d == 0 ? "±0" : "\(d > 0 ? "↑" : "↓")\(abs(d))")
        } else { title += m.trend }
        b.title = (m.level == 0 ? " !" : "") + title
        b.toolTip = "WiFiPace · \(m.score)/100 · \(r.signal) dBm"
    }
}
