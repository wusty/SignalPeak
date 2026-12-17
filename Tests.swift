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
        m.record(75,at:0)
        m.mark()
        m.record(72,at:1)
        precondition(m.level == 4 && m.delta == -1)
        for hz in [1,2,4,10,20] {
            var meter = Meter()
            meter.record(50,at:0)
            meter.mark()
            for tick in 1..<(5*hz) {
                meter.record(100,at:Double(tick)/Double(hz))
            }
            precondition(meter.best == nil && meter.delta == 50)
            for tick in (5*hz)...(10*hz) {
                meter.record(100,at:Double(tick)/Double(hz))
            }
            precondition(meter.best == 100)
        }
        for tick in 1...40 { m.record(90,at:1 + Double(tick)/20) }
        precondition(m.baseline == 75 && m.best == nil)
        m.record(90,at:4)
        m.record(90,at:5)
        precondition(m.best != nil && m.delta == 15)
        print("Passed")
    }
}
