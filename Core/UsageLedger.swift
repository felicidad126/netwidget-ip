import Foundation

public enum InterfaceKind { case wifi, cellular }

public struct Counter: Codable, Equatable {
    public var received: UInt64
    public var sent: UInt64
    public init(received: UInt64, sent: UInt64) {
        self.received = received
        self.sent = sent
    }
    public var total: UInt64 { received + sent }

    /// Trafik sejak `previous`. iOS dapat memotong counter ke 32 bit (berputar tiap ~4,29 GB),
    /// dan counter kembali ke nol jika interface dibuat ulang.
    public func delta(since previous: Counter) -> Counter {
        Counter(received: Self.delta(previous.received, received),
                sent: Self.delta(previous.sent, sent))
    }

    private static func delta(_ old: UInt64, _ new: UInt64) -> UInt64 {
        if new >= old { return new - old }
        let wrap: UInt64 = 1 << 32
        if old < wrap && old >= wrap / 2 { return wrap - old + new }
        return new
    }
}

/// Counter kumulatif per interface (en0, pdp_ip0, ...) pada satu saat.
public struct Snapshot: Codable, Equatable {
    public var date: Date
    public var bootTime: Date
    public var counters: [String: Counter]
    public init(date: Date, bootTime: Date, counters: [String: Counter]) {
        self.date = date
        self.bootTime = bootTime
        self.counters = counters
    }

    public static func kind(of name: String) -> InterfaceKind? {
        if name == "en0" { return .wifi }
        if name.hasPrefix("pdp_ip") { return .cellular }
        return nil // utun (VPN) diabaikan supaya trafik tidak terhitung dua kali
    }

    /// Trafik sejak `previous`, per interface.
    public func traffic(since previous: Snapshot) -> [String: Counter] {
        // kern.boottime ikut bergeser saat jam dikoreksi, jadi beri toleransi.
        let rebooted = bootTime.timeIntervalSince(previous.bootTime) > 120
        return counters.reduce(into: [:]) { result, item in
            let old = rebooted ? nil : previous.counters[item.key]
            result[item.key] = old.map { item.value.delta(since: $0) } ?? item.value
        }
    }
}

public struct Throughput: Codable, Equatable {
    public var down: Double // bit per detik
    public var up: Double
    public init(down: Double, up: Double) {
        self.down = down
        self.up = up
    }
    public init?(from first: Snapshot, to second: Snapshot) {
        let seconds = second.date.timeIntervalSince(first.date)
        guard seconds > 0 else { return nil }
        let moved = second.traffic(since: first).values
        down = Double(moved.reduce(0) { $0 + $1.received }) * 8 / seconds
        up = Double(moved.reduce(0) { $0 + $1.sent }) * 8 / seconds
    }
}

public struct Usage: Codable, Equatable {
    public var wifi: UInt64 = 0
    public var cellular: UInt64 = 0
    public init(wifi: UInt64 = 0, cellular: UInt64 = 0) {
        self.wifi = wifi
        self.cellular = cellular
    }
}

/// iOS hanya memberi counter sejak boot, jadi pemakaian harian dijumlahkan sendiri.
public struct UsageLedger: Codable, Equatable {
    public private(set) var days: [String: Usage] = [:]
    public private(set) var last: Snapshot?
    public private(set) var startedAt: Date?
    public init() {}

    public mutating func record(_ snapshot: Snapshot, calendar: Calendar = .current) {
        defer { last = snapshot }
        guard let last else {
            startedAt = snapshot.date
            return
        }
        var today = days[Self.key(snapshot.date, calendar)] ?? Usage()
        for (name, moved) in snapshot.traffic(since: last) {
            switch Snapshot.kind(of: name) {
            case .wifi: today.wifi += moved.total
            case .cellular: today.cellular += moved.total
            case nil: break
            }
        }
        days[Self.key(snapshot.date, calendar)] = today
        if let cutoff = calendar.date(byAdding: .day, value: -70, to: snapshot.date) {
            let oldest = Self.key(cutoff, calendar)
            days = days.filter { $0.key >= oldest }
        }
    }

    public func usage(from start: Date, calendar: Calendar = .current) -> Usage {
        let first = Self.key(start, calendar)
        return days.filter { $0.key >= first }.values.reduce(into: Usage()) {
            $0.wifi += $1.wifi
            $0.cellular += $1.cellular
        }
    }

    /// Awal periode berjalan untuk tanggal reset 1...28.
    public static func periodStart(resetDay: Int, now: Date, calendar: Calendar = .current) -> Date {
        let day = min(max(resetDay, 1), 28)
        var parts = calendar.dateComponents([.year, .month], from: now)
        parts.day = day
        let thisMonth = calendar.date(from: parts)!
        return thisMonth <= now ? thisMonth : calendar.date(byAdding: .month, value: -1, to: thisMonth)!
    }

    private static func key(_ date: Date, _ calendar: Calendar) -> String {
        let p = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!)
    }
}
