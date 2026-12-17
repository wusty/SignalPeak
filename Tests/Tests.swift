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
        testRefresh()
        testProbes()
        testPackets()
        if CommandLine.arguments.contains("--loopback") {
            print("Loopback:", Router.ping("127.0.0.1", interface: "lo0"))
        }
        print("Passed")
    }

    static func testRefresh() {
        for open in [true, false] {
            for comparing in [true, false] {
                for manual in Refresh.choices {
                    let actual = Refresh.milliseconds(manual: manual, connected: true, open: open, comparing: comparing)
                    let automatic = comparing ? 100 : (open ? 500 : 5000)
                    precondition(actual == (manual == 0 ? automatic : manual))
                    precondition(Refresh.milliseconds(manual: manual, connected: false, open: open, comparing: comparing) == 10000)
                }
            }
        }
        precondition(Refresh.milliseconds(manual: 0, connected: true, open: false, comparing: false, lowPower: true) == 10000)
        precondition(Refresh.milliseconds(manual: 100, connected: true, open: false, comparing: false, lowPower: true) == 100)
        var sparse = Meter()
        for tick in 0...12 { sparse.record(98, at: Double(tick * 5)) }
        precondition(sparse.best == nil)
        sparse.mark(at: 60)
        precondition(!sparse.expire(at: 659))
        sparse.mark(at: 659)
        precondition(!sparse.expire(at: 660))
        precondition(sparse.expire(at: 1259) && sparse.baseline == nil)
        var meter = Meter()
        for second in stride(from: 0, through: 12, by: 2) {
            meter.record(80, at: Double(second))
        }
        precondition(meter.best == 80)
    }

    static func testProbes() {
        var window = ProbeWindow()
        func reading() -> Reading {
            Reading(signal: -55, noise: -90, rate: 500, probes: window.samples)
        }
        for _ in 0..<12 { window.record(.timeout) }
        precondition(reading().loss == nil)
        window.record(.reply(2))
        let healthy = reading().score
        for _ in 0..<9 { window.record(.timeout) }
        let degraded = reading().score
        window.record(.timeout)
        precondition(reading().loss == 1 && reading().latency == nil)
        precondition(reading().score < degraded && degraded < healthy)
        for _ in 0..<10 { window.record(.reply(2)) }
        precondition(reading().loss == 0 && reading().score == healthy)
        window.record(.unavailable)
        precondition(reading().loss == nil)
    }

    static func testPackets() {
        let request: [UInt8] = [8,0,0,0,0,1,0,2,1,2,3,4,5,6,7,8]
        var reply = request
        reply[0] = 0
        let sum = Router.checksum(reply)
        precondition(sum == 0xefe8)
        reply[2] = UInt8(sum >> 8)
        reply[3] = UInt8(truncatingIfNeeded: sum)
        precondition(Router.matches(reply[...], request: request))
        let wrapped = [UInt8(0x45)] + Array(repeating: UInt8(0), count: 19) + reply
        precondition(Router.matches(wrapped[...], request: request))
        precondition(!Router.matches(reply.prefix(7), request: request))
        var other = request
        other[8] = 99
        precondition(!Router.matches(reply[...], request: other))
        reply[2] ^= 1
        precondition(!Router.matches(reply[...], request: request))
    }
}
