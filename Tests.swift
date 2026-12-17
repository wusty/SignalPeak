@main struct Tests {
    static func main() {
        let strong = Reading(signal:-45,noise:-90,rate:1200,probes:[1,2,3])
        precondition(strong.score == 100 && strong.latency == 2)
        let weak = Reading(signal:-85,noise:-95,rate:nil,probes:[])
        precondition(weak.score == 0 && weak.loss == nil)
        let mixed = Reading(signal:-65,noise:nil,rate:nil,probes:[])
        precondition(mixed.score == 50)
        let loss = Reading(signal:-45,noise:-90,rate:1200,probes:[nil,2])
        precondition(loss.score == 85 && loss.loss == 0.5)
        var m = Meter()
        m.record(75)
        m.mark()
        m.record(72)
        precondition(m.level == 4 && m.delta == -1)
        for _ in 0..<70 { m.record(100) }
        precondition(m.best == 100 && m.delta == 25 && m.scores.count == 60)
        print("Passed")
    }
}
