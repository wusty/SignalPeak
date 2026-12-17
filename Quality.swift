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
        add(latency, 80, 3, 15)
        add(loss, 0.25, 0, 15)
        add(rate, 0, 1200, 10)
        return total * 100 / weights
    }
}

struct Meter {
    var recent = [(time:Double, value:Double)]()
    var scores = [(time:Double, value:Int)]()
    var baseline: Int?
    var best: Int?
    var level = 0
    var score: Int { scores.last?.value ?? 0 }
    var delta: Int? { baseline.map { score - $0 } }
    var trend: String {
        guard let newest = scores.last,
              let previous = scores.last(where:{ newest.time - $0.time >= 4 }) else { return "" }
        let change = score - previous.value
        return change >= 3 ? "↑" : change <= -3 ? "↓" : ""
    }
    mutating func record(_ raw: Double, at now: Double) {
        recent.removeAll { now - $0.time >= 3 }
        recent.append((now,raw))
        let mean = recent.reduce(0) { $0 + $1.value } / Double(recent.count)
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
    mutating func mark() {
        baseline = score
        best = nil
        scores = Array(scores.suffix(1))
    }
}
