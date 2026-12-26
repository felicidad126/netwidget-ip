import Foundation

/// Disimpan di sandbox widget sendiri, jadi tidak perlu App Group.
actor Store {
    static let shared = Store()
    private let defaults = UserDefaults.standard

    struct Reading {
        var ledger: UsageLedger
        var live: Throughput?
    }

    /// Mengambil dua sampel berjarak satu detik: untuk trafik saat ini dan untuk menambah pemakaian.
    func read() async -> Reading {
        let first = NetworkReader.snapshot()
        try? await Task.sleep(for: .seconds(1))
        guard let second = NetworkReader.snapshot() else { return Reading(ledger: ledger, live: nil) }
        var updated = ledger
        updated.record(second)
        save(updated, "ledger")
        return Reading(ledger: updated, live: first.flatMap { Throughput(from: $0, to: second) })
    }

    var lastTest: SpeedResult? { load("speedTest") }
    var lastTestFailed: Bool { defaults.bool(forKey: "speedTestFailed") }

    private var testing = false

    /// Ketukan berulang diabaikan selama tes berjalan supaya kuota tidak terpakai berkali-kali.
    func runSpeedTest() async {
        guard !testing else { return }
        testing = true
        defer { testing = false }
        do {
            save(try await SpeedTest.run(), "speedTest")
            defaults.set(false, forKey: "speedTestFailed")
        } catch {
            defaults.set(true, forKey: "speedTestFailed")
        }
    }

    private var ledger: UsageLedger { load("ledger") ?? UsageLedger() }

    private func load<T: Decodable>(_ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }
}
