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
    var recent = [Double]()
    var scores = [Int]()
    var baseline: Int?
    var best: Int?
    var level = 0
    var score: Int { scores.last ?? 0 }
    var delta: Int? { baseline.map { score - $0 } }
    var trend: String {
        guard scores.count >= 5 else { return "" }
        let change = score - scores[scores.count-5]
        return change >= 3 ? "↑" : change <= -3 ? "↓" : ""
    }
    mutating func record(_ raw: Double) {
        recent = Array((recent + [raw]).suffix(3))
        scores = Array((scores + [Int((recent.reduce(0,+)/Double(recent.count)).rounded())]).suffix(60))
        let cuts = [20,40,60,75,90]
        let margin = scores.count == 1 ? 0 : 1
        while level < 5 && score >= cuts[level] + margin { level += 1 }
        while level > 0 && score < cuts[level-1] - margin { level -= 1 }
        if scores.count >= 5 {
            best = max(best ?? 0, scores.suffix(5).reduce(0,+)/5)
        }
    }
    mutating func mark() {
        baseline = score
        best = nil
        scores = [score]
    }
}
