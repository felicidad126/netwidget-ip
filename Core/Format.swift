import Foundation

public enum Format {
    /// Satuan desimal (1 GB = 1.000.000.000 byte), sama seperti Pengaturan iOS.
    public static func bytes(_ value: UInt64) -> String {
        scaled(Double(value), units: ["B", "KB", "MB", "GB", "TB"])
    }

    public static func bits(_ perSecond: Double) -> String {
        scaled(perSecond, units: ["bps", "Kbps", "Mbps", "Gbps"])
    }

    private static func scaled(_ value: Double, units: [String]) -> String {
        var value = value, unit = 0
        while value >= 999.5 && unit < units.count - 1 {
            value /= 1000
            unit += 1
        }
        let digits = unit == 0 || value >= 99.95 ? 0 : 1
        let number = String(format: "%.\(digits)f", value).replacingOccurrences(of: ".", with: ",")
        return "\(number) \(units[unit])"
    }
}
