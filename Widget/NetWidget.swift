import AppIntents
import SwiftUI
import WidgetKit

// MARK: Tombol dan pengaturan

/// Setelah intent selesai, iOS memuat ulang timeline, dan di sanalah datanya dibaca.
struct RefreshIntent: AppIntent {
    static var title: LocalizedStringResource = "Perbarui jaringan"
    static var isDiscoverable = false
    func perform() async throws -> some IntentResult { .result() }
}

struct SpeedTestIntent: AppIntent {
    static var title: LocalizedStringResource = "Tes kecepatan"
    static var isDiscoverable = false
    func perform() async throws -> some IntentResult {
        await Store.shared.runSpeedTest()
        return .result()
    }
}

struct SettingsIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Pengaturan"
    @Parameter(title: "Tanggal reset kuota", default: 1, inclusiveRange: (1, 28))
    var resetDay: Int
}

// MARK: Data

struct NetEntry: TimelineEntry {
    var date: Date
    var connection: ConnectionInfo
    var live: Throughput?
    var today: Usage
    var period: Usage
    var periodStart: Date
    var test: SpeedResult?
    var testFailed = false

    static let sample = NetEntry(
        date: .now, connection: .placeholder, live: Throughput(down: 12_400_000, up: 1_800_000),
        today: Usage(wifi: 2_100_000_000, cellular: 340_000_000),
        period: Usage(wifi: 48_300_000_000, cellular: 9_700_000_000),
        periodStart: UsageLedger.periodStart(resetDay: 1, now: .now),
        test: SpeedResult(date: .now, speed: Throughput(down: 94_000_000, up: 31_000_000), latency: 18))
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> NetEntry { .sample }

    func snapshot(for configuration: SettingsIntent, in context: Context) async -> NetEntry {
        context.isPreview ? .sample : await entry(configuration)
    }

    func timeline(for configuration: SettingsIntent, in context: Context) async -> Timeline<NetEntry> {
        Timeline(entries: [await entry(configuration)], policy: .after(.now + 15 * 60))
    }

    private func entry(_ configuration: SettingsIntent) async -> NetEntry {
        let connection = await NetworkReader.connection()
        let reading = await Store.shared.read()
        let start = UsageLedger.periodStart(resetDay: configuration.resetDay, now: .now)
        return NetEntry(date: .now, connection: connection, live: reading.live,
                        today: reading.ledger.usage(from: .now),
                        period: reading.ledger.usage(from: start), periodStart: start,
                        test: await Store.shared.lastTest, testFailed: await Store.shared.lastTestFailed)
    }
}

// MARK: Tampilan

struct NetWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NetEntry

    var body: some View {
        switch family {
        case .accessoryRectangular: lockScreen
        case .systemMedium: medium
        default: small
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer(minLength: 4)
            live
            Spacer(minLength: 4)
            usageRow("Seluler", entry.period.cellular)
            usageRow("Wi-Fi", entry.period.wifi)
        }
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                header
                Spacer(minLength: 4)
                live
                Spacer(minLength: 4)
                Text(entry.connection.address ?? " ").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text("Sejak \(entry.periodStart, format: .dateTime.day().month(.abbreviated))")
                    .font(.caption2).foregroundStyle(.secondary)
                usageRow("Seluler", entry.period.cellular)
                usageRow("Wi-Fi", entry.period.wifi)
                usageRow("Hari ini", entry.today.cellular + entry.today.wifi)
                Spacer(minLength: 2)
                testButton
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var lockScreen: some View {
        VStack(alignment: .leading) {
            Label(entry.connection.name, systemImage: entry.connection.symbol).font(.headline)
            Text("↓ \(speed(entry.live?.down))  ↑ \(speed(entry.live?.up))").invalidatableContent()
            Text("Seluler \(Format.bytes(entry.period.cellular))")
        }
        .font(.caption)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Image(systemName: entry.connection.symbol).foregroundStyle(.tint)
            Text(entry.connection.name).fontWeight(.semibold)
            Spacer()
            Button(intent: RefreshIntent()) { Image(systemName: "arrow.clockwise") }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Perbarui")
        }
        .font(.subheadline)
        .lineLimit(1)
    }

    private var live: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("↓ \(speed(entry.live?.down))").font(.title3.weight(.semibold))
            Text("↑ \(speed(entry.live?.up))").font(.subheadline)
            Text("pukul \(entry.date, style: .time)").font(.caption2).foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .invalidatableContent()
    }

    private var testButton: some View {
        Button(intent: SpeedTestIntent()) {
            VStack(spacing: 0) {
                if entry.testFailed {
                    Text("Tes gagal, coba lagi").fontWeight(.semibold)
                } else if let test = entry.test {
                    Text("↓ \(speed(test.speed.down))  ↑ \(speed(test.speed.up))").fontWeight(.semibold)
                    Text("Tes \(test.date, style: .time) · \(Int(test.latency)) ms").foregroundStyle(.secondary)
                } else {
                    Text("Tes kecepatan").fontWeight(.semibold)
                }
            }
            .font(.caption2)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity)
            .invalidatableContent()
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    private func usageRow(_ title: String, _ bytes: UInt64) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(Format.bytes(bytes)).fontWeight(.medium).monospacedDigit()
        }
        .font(.caption)
        .lineLimit(1)
    }

    private func speed(_ value: Double?) -> String { value.map(Format.bits) ?? "–" }
}

@main
struct NetWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NetWidget", intent: SettingsIntent.self, provider: Provider()) { entry in
            NetWidgetView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Info Jaringan")
        .description("Koneksi, pemakaian data, dan kecepatan.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}
