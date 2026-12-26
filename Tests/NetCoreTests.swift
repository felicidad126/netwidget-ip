import XCTest
@testable import NetCore

final class NetCoreTests: XCTestCase {
    let boot = Date(timeIntervalSince1970: 1_800_000_000)
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Jakarta")!
        return c
    }()

    func snap(_ t: TimeInterval, wifi: UInt64 = 0, cell: UInt64 = 0, boot b: TimeInterval = 0) -> Snapshot {
        Snapshot(date: boot + t, bootTime: boot + b, counters: [
            "en0": Counter(received: wifi, sent: 0),
            "pdp_ip0": Counter(received: cell, sent: 0),
        ])
    }

    func total(_ snaps: [Snapshot]) -> Usage {
        var ledger = UsageLedger()
        snaps.forEach { ledger.record($0, calendar: cal) }
        return ledger.usage(from: boot, calendar: cal)
    }

    func testFirstSampleIsBaselineOnly() {
        XCTAssertEqual(total([snap(10, wifi: 500, cell: 900)]), Usage())
    }

    func testAccumulates() {
        XCTAssertEqual(total([snap(10, wifi: 500), snap(20, wifi: 800, cell: 50), snap(30, wifi: 900, cell: 70)]),
                       Usage(wifi: 400, cellular: 70))
    }

    func testRebootCountsFromZeroEvenIfCounterIsHigher() {
        XCTAssertEqual(total([snap(10, wifi: 500), snap(1000, wifi: 700, boot: 900)]).wifi, 700)
    }

    func testClockCorrectionIsNotReboot() {
        XCTAssertEqual(total([snap(10, wifi: 500), snap(1000, wifi: 700, boot: 30)]).wifi, 200)
    }

    func test32BitWrap() {
        XCTAssertEqual(total([snap(10, wifi: (1 << 32) - 100), snap(20, wifi: 50)]).wifi, 150)
    }

    func testInterfaceResetIsNotWrap() {
        XCTAssertEqual(total([snap(10, cell: 5_000_000), snap(20, cell: 300)]).cellular, 300)
    }

    func testPeriodStart() {
        func d(_ y: Int, _ m: Int, _ day: Int, _ h: Int = 0) -> Date {
            cal.date(from: DateComponents(year: y, month: m, day: day, hour: h))!
        }
        XCTAssertEqual(UsageLedger.periodStart(resetDay: 1, now: d(2026, 12, 26, 9), calendar: cal), d(2026, 12, 1))
        XCTAssertEqual(UsageLedger.periodStart(resetDay: 20, now: d(2027, 1, 5), calendar: cal), d(2026, 12, 20))
        XCTAssertEqual(UsageLedger.periodStart(resetDay: 5, now: d(2027, 1, 5), calendar: cal), d(2027, 1, 5))
    }

    func testThroughputAndFormat() {
        let speed = Throughput(from: snap(0), to: snap(2, wifi: 2_500_000))
        XCTAssertEqual(speed?.down, 10_000_000)
        XCTAssertEqual(Format.bits(10_000_000), "10,0 Mbps")
        XCTAssertEqual(Format.bytes(12_340_000_000), "12,3 GB")
        XCTAssertEqual(Format.bytes(999_950), "1,0 MB")
        XCTAssertEqual(Format.bytes(0), "0 B")
    }
}
