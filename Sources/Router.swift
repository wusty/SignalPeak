import Foundation
import Darwin

enum ProbeResult {
    case unavailable, timeout, reply(Double)
}

struct ProbeWindow {
    private(set) var samples: [Double?] = []

    mutating func record(_ result: ProbeResult) {
        switch result {
        case .unavailable: samples.removeAll()
        case .timeout:
            // Only count missed replies once this gateway has answered.
            guard !samples.isEmpty else { return }
            samples.append(nil)
        case .reply(let ms): samples.append(ms)
        }
        if samples.count > 10 { samples.removeFirst() }
    }
}

enum Router {
    static func checksum(_ bytes: [UInt8]) -> UInt16 {
        var sum: UInt32 = 0
        for i in bytes.indices {
            sum += UInt32(bytes[i]) << (i.isMultiple(of: 2) ? 8 : 0)
        }
        while sum > 65535 { sum = (sum & 65535) + (sum >> 16) }
        return ~UInt16(sum)
    }

    static func matches(_ bytes: ArraySlice<UInt8>, request: [UInt8]) -> Bool {
        guard let first = bytes.first else { return false }
        // Darwin can return the IPv4 header ahead of the ICMP message.
        let offset = first >> 4 == 4 ? Int(first & 15) * 4 : 0
        guard offset == 0 || offset >= 20 else { return false }
        let echo = Array(bytes.dropFirst(offset))
        return echo.count == request.count && echo.count >= 16 &&
            echo[0] == 0 && echo[1] == 0 && echo.dropFirst(6).elementsEqual(request.dropFirst(6)) &&
            checksum(echo) == 0
    }

    static func ping(_ router: String, interface: String) -> ProbeResult {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        var index = if_nametoindex(interface)
        guard index != 0, inet_pton(AF_INET, router, &address.sin_addr) == 1 else { return .unavailable }
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP)
        guard fd >= 0 else { return .unavailable }
        defer { close(fd) }
        guard setsockopt(fd, IPPROTO_IP, IP_BOUND_IF, &index, socklen_t(MemoryLayout.size(ofValue: index))) == 0
            else { return .unavailable }

        var packet: [UInt8] = [8, 0, 0, 0] + (0..<12).map { _ in UInt8.random(in: 0...255) }
        let sum = checksum(packet)
        packet[2] = UInt8(sum >> 8)
        packet[3] = UInt8(truncatingIfNeeded: sum)
        let start = DispatchTime.now().uptimeNanoseconds
        let sent = withUnsafePointer(to: address) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                sendto(fd, packet, packet.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard sent == packet.count else { return .unavailable }
        var poller = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        var buffer = [UInt8](repeating: 0, count: 512)
        while true {
            let elapsed = Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
            guard elapsed < 750 else { return .timeout }
            let ready = poll(&poller, 1, Int32(750 - elapsed))
            if ready == 0 { return .timeout }
            if ready < 0 && errno == EINTR { continue }
            guard ready > 0 else { return .unavailable }
            var source = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let count = withUnsafeMutablePointer(to: &source) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    recvfrom(fd, &buffer, 512, MSG_DONTWAIT, $0, &length)
                }
            }
            guard count > 0 else { return .unavailable }
            if source.sin_addr.s_addr == address.sin_addr.s_addr && matches(buffer[..<count], request: packet) {
                return .reply(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
            }
        }
    }
}
