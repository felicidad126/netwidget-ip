import CoreTelephony
import Darwin
import Foundation
import Network

struct ConnectionInfo {
    var name: String
    var symbol: String
    var address: String?

    static let placeholder = ConnectionInfo(name: "Wi-Fi", symbol: "wifi", address: "192.168.1.10")
}

enum NetworkReader {
    /// Counter Wi-Fi dan seluler sejak iPhone dinyalakan.
    static func snapshot() -> Snapshot? {
        guard let boot = bootTime() else { return nil }
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var size = 0
        guard sysctl(&mib, 6, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        size += 4096 // daftar interface bisa bertambah di antara dua panggilan
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 6, &buffer, &size, nil, 0) == 0 else { return nil }

        let infoType: UInt8 = 0x12 // RTM_IFINFO2; net/route.h tidak ada di SDK iOS
        var counters: [String: Counter] = [:]
        buffer.withUnsafeBytes { raw in
            var offset = 0
            // Setiap pesan diawali: panjang (UInt16), versi (UInt8), tipe (UInt8).
            while offset + 4 <= size {
                let length = Int(raw.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
                guard length > 0 else { break }
                if raw[offset + 3] == infoType, offset + MemoryLayout<if_msghdr2>.size <= size {
                    let message = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    var chars = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    if if_indextoname(UInt32(message.ifm_index), &chars) != nil {
                        let name = String(cString: chars)
                        if Snapshot.kind(of: name) != nil {
                            counters[name] = Counter(received: message.ifm_data.ifi_ibytes,
                                                     sent: message.ifm_data.ifi_obytes)
                        }
                    }
                }
                offset += length
            }
        }
        return counters.isEmpty ? nil : Snapshot(date: Date(), bootTime: boot, counters: counters)
    }

    static func connection() async -> ConnectionInfo {
        let path = await currentPath()
        guard path.status == .satisfied else {
            return ConnectionInfo(name: "Offline", symbol: "wifi.slash", address: nil)
        }
        if path.usesInterfaceType(.wifi) {
            return ConnectionInfo(name: "Wi-Fi", symbol: "wifi", address: address(of: "en0"))
        }
        if path.usesInterfaceType(.cellular) {
            return ConnectionInfo(name: cellularName(), symbol: "antenna.radiowaves.left.and.right",
                                  address: address(of: "pdp_ip0"))
        }
        return ConnectionInfo(name: "Terhubung", symbol: "network", address: nil)
    }

    private static func currentPath() async -> NWPath {
        await withCheckedContinuation { continuation in
            let monitor = NWPathMonitor()
            var answered = false // hanya disentuh di queue serial di bawah
            monitor.pathUpdateHandler = { path in
                guard !answered else { return }
                answered = true
                monitor.cancel()
                continuation.resume(returning: path)
            }
            monitor.start(queue: DispatchQueue(label: "path"))
        }
    }

    private static func cellularName() -> String {
        let info = CTTelephonyNetworkInfo()
        let technologies = info.serviceCurrentRadioAccessTechnology ?? [:]
        let active = info.dataServiceIdentifier.flatMap { technologies[$0] } ?? technologies.values.first
        switch active {
        case CTRadioAccessTechnologyNR, CTRadioAccessTechnologyNRNSA: return "5G"
        case CTRadioAccessTechnologyLTE: return "4G"
        case CTRadioAccessTechnologyWCDMA, CTRadioAccessTechnologyHSDPA, CTRadioAccessTechnologyHSUPA: return "3G"
        default: return "Seluler"
        }
    }

    private static func address(of interface: String) -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        for item in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard String(cString: item.pointee.ifa_name) == interface,
                  let socketAddress = item.pointee.ifa_addr,
                  socketAddress.pointee.sa_family == UInt8(AF_INET) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(socketAddress, socklen_t(socketAddress.pointee.sa_len),
                           &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                return String(cString: host)
            }
        }
        return nil
    }

    private static func bootTime() -> Date? {
        var value = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &value, &size, nil, 0) == 0 else { return nil }
        return Date(timeIntervalSince1970: Double(value.tv_sec) + Double(value.tv_usec) / 1_000_000)
    }
}
