import Foundation

struct Reading {
    let signal: Int
    let noise: Int?
    let rate: Double?
    let probes: [Double?]
    var snr: Int? { noise.map { signal - $0 } }
    var latency: Double? {
        let times = probes.compactMap { $0 }.sorted()
        return times.isEmpty ? nil : times[times.count / 2]
    }
    var loss: Double? {
        probes.isEmpty ? nil : Double(probes.filter { $0 == nil }.count) / Double(probes.count)
    }
    var score: Double {
        var total = 0.0, weights = 0.0
        func add(_ value: Double?, _ low: Double, _ high: Double, _ weight: Double) {
            guard let value else { return }
            total += weight * min(1, max(0, (value-low)/(high-low)))
            weights += weight
        }
        add(Double(signal), -85, -45, 25)
        add(snr.map(Double.init), 10, 45, 35)
        add(loss == 1 ? 80 : latency, 80, 3, 15)
        add(loss, 0.25, 0, 15)
        add(rate, 0, 1200, 10)
        return total * 100 / weights
    }
}

struct Meter {
    var recent = [(time:Double, value:Double)]()
    var scores = [(time:Double, value:Int)]()
    private(set) var baseline: Int?
    private var deadline: Double?

    mutating func endComparison() {
        baseline = nil
        deadline = nil
    }

    mutating func expire(at now: Double) -> Bool {
        guard let deadline, now >= deadline else { return false }
        endComparison()
        return true
    }
    var best: Int?
    var level = 0
    var score: Int { scores.last?.value ?? 0 }
    var delta: Int? { baseline.map { score - $0 } }
    mutating func record(_ raw: Double, at now: Double) {
        recent.removeAll { now - $0.time >= 3 }
        recent.append((now,raw))
        let mean = recent.reduce(0) { $0 + $1.value } / Double(recent.count)
        // Sparse background samples cannot establish a sustained five-second peak.
        if let last = scores.last, now - last.time > 2.5 { scores.removeAll() }
        scores.removeAll { now - $0.time > 6 }
        scores.append((now,Int(mean.rounded())))
        let cuts = [20,40,60,75,90]
        let margin = scores.count == 1 ? 0 : 1
        while level < 5 && score >= cuts[level] + margin { level += 1 }
        while level > 0 && score < cuts[level-1] - margin { level -= 1 }
        if let first = scores.first, now - first.time >= 5 {
            let window = scores.suffix(from:scores.firstIndex { now - $0.time < 5 } ?? scores.endIndex)
            best = max(best ?? 0, window.reduce(0) { $0 + $1.value } / window.count)
        }
    }
    mutating func mark(at now: Double = ProcessInfo.processInfo.systemUptime) {
        deadline = now + 600
        baseline = score
        best = nil
        scores = Array(scores.suffix(1))
    }
}

enum Refresh {
    static let choices = [0, 1000, 500, 250, 100, 50]
    static func milliseconds(manual: Int, connected: Bool, open: Bool, comparing: Bool, lowPower: Bool = false) -> Int {
        guard connected else { return 10000 }
        if manual > 0 { return manual }
        if comparing { return 100 }
        return open ? 500 : (lowPower ? 10000 : 5000)
    }
}
