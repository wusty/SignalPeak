import Foundation
import CoreWLAN

enum Diagnostics {
    // A changed value proves an update. Identical values do not prove caching.
    static func benchmark() {
        guard let wifi = CWWiFiClient.shared().interface(), wifi.rssiValue() < 0 else {
            print("No Wi-Fi sample. Connect to Wi-Fi and run from a local Terminal.")
            return
        }
        let start = ProcessInfo.processInfo.systemUptime
        var last: Int?
        var changes = 0, samples = 0
        var durations = [Double]()
        for tick in 0..<200 {
            let delay = start + Double(tick) * 0.05 - ProcessInfo.processInfo.systemUptime
            if delay > 0 { Thread.sleep(forTimeInterval: delay) }
            let before = ProcessInfo.processInfo.systemUptime
            let signal = wifi.rssiValue()
            durations.append((ProcessInfo.processInfo.systemUptime - before) * 1000)
            guard (-126 ... -1).contains(signal) else { continue }
            if let last, last != signal { changes += 1 }
            last = signal
            samples += 1
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        print(String(format: "200 queries in %.2f seconds. Median query %.2f ms.", elapsed, durations.sorted()[100]))
        print("\(samples) valid readings, \(changes) signal changes. Equal values may be fresh readings.")
    }
}
