import SwiftUI

@main
struct NetApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @State private var connection: ConnectionInfo?
    @State private var latest: Snapshot?
    @State private var live: Throughput?
    @State private var result: SpeedResult?
    @State private var testing = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                Section("Koneksi") {
                    LabeledContent("Jenis", value: connection?.name ?? "–")
                    LabeledContent("Alamat IP", value: connection?.address ?? "–")
                }
                Section("Trafik saat ini") {
                    LabeledContent("Unduh", value: live.map { Format.bits($0.down) } ?? "–")
                    LabeledContent("Unggah", value: live.map { Format.bits($0.up) } ?? "–")
                }
                Section {
                    LabeledContent("Seluler", value: total(.cellular))
                    LabeledContent("Wi-Fi", value: total(.wifi))
                } header: {
                    Text("Sejak iPhone dinyalakan")
                } footer: {
                    Text("Total per periode kuota dihitung oleh widget, mulai saat widget dipasang.")
                }
                Section {
                    if let result {
                        LabeledContent("Unduh", value: Format.bits(result.speed.down))
                        LabeledContent("Unggah", value: Format.bits(result.speed.up))
                        LabeledContent("Latensi", value: "\(Int(result.latency)) ms")
                    }
                    if failed { Text("Tes gagal. Periksa koneksi lalu coba lagi.").foregroundStyle(.red) }
                    Button(testing ? "Mengukur…" : "Mulai tes", action: runTest).disabled(testing)
                } header: {
                    Text("Tes kecepatan")
                } footer: {
                    Text("Memakai data hingga sekitar 33 MB setiap tes.")
                }
            }
            .monospacedDigit()
            .navigationTitle("Info Jaringan")
        }
        .task { await poll() }
    }

    private func total(_ kind: InterfaceKind) -> String {
        guard let latest else { return "–" }
        return Format.bytes(latest.counters.filter { Snapshot.kind(of: $0.key) == kind }
            .values.reduce(0) { $0 + $1.total })
    }

    private func poll() async {
        while !Task.isCancelled {
            if let snapshot = NetworkReader.snapshot() {
                live = latest.flatMap { Throughput(from: $0, to: snapshot) }
                latest = snapshot
            }
            connection = await NetworkReader.connection()
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func runTest() {
        testing = true
        failed = false
        Task {
            do { result = try await SpeedTest.run() } catch { failed = true }
            testing = false
        }
    }
}
