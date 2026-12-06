import CoreGraphics
import Darwin
import Foundation
import MacVeyraCore
import SystemConfiguration

public enum SpotlightProbe {
    public static func volumes() -> [SpotlightIndex]? {
        guard let output = try? ProcessRunner.run("/usr/bin/mdutil", ["-as"]), output.status == 0 else { return nil }
        return SpotlightIndex.parse(output.stdout)
    }

    public static func isWorker(_ process: ProcessSample) -> Bool {
        guard process.path?.hasPrefix("/System/") == true else { return false }
        return ["mds", "mds_stores", "mdworker", "mdworker_shared"].contains(process.name)
    }
}

public enum HealthProbe {
    /// Lê metadados das duas pastas de DiagnosticReports sem abrir seus arquivos.
    public static func recentReports(now: Date = Date()) -> IncidentSummary {
        let manager = FileManager.default
        let locations = [manager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports"),
                         URL(fileURLWithPath: "/Library/Logs/DiagnosticReports", isDirectory: true)]
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .creationDateKey, .contentModificationDateKey]
        var files: [(name: String, date: Date)] = []
        var readable = 0
        for location in locations {
            guard let items = try? manager.contentsOfDirectory(at: location, includingPropertiesForKeys: Array(keys),
                                                               options: [.skipsHiddenFiles]) else { continue }
            readable += 1
            for item in items {
                guard let info = try? item.resourceValues(forKeys: keys), info.isRegularFile == true,
                      let date = info.creationDate ?? info.contentModificationDate else { continue }
                files.append((item.lastPathComponent, date))
            }
        }
        return IncidentSummary(files: files, endingAt: now, since: now.addingTimeInterval(-7 * 86_400),
                               locationsRead: readable, locationsUnavailable: locations.count - readable)
    }
}

public struct DisplaySample: Sendable, Identifiable {
    public let id: UInt32
    public let isBuiltIn: Bool
    public let isMain: Bool
    public let logicalWidth: Int?
    public let logicalHeight: Int?
    public let pixelWidth: Int?
    public let pixelHeight: Int?
    public let refreshRate: Double?
}

public enum GraphicsProbe {
    public static func displays() -> [DisplaySample]? {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success else { return nil }
        if count == 0 { return [] }
        let capacity = count
        var ids = Array(repeating: CGDirectDisplayID(0), count: Int(capacity))
        guard CGGetActiveDisplayList(capacity, &ids, &count) == .success, count <= capacity else { return nil }
        return ids.prefix(Int(count)).map { id in
            let mode = CGDisplayCopyDisplayMode(id)
            let refresh = mode?.refreshRate
            return DisplaySample(id: id, isBuiltIn: CGDisplayIsBuiltin(id) != 0, isMain: CGDisplayIsMain(id) != 0,
                                 logicalWidth: mode?.width, logicalHeight: mode?.height,
                                 pixelWidth: mode?.pixelWidth, pixelHeight: mode?.pixelHeight,
                                 refreshRate: refresh.flatMap { $0.isFinite && $0 > 0 ? $0 : nil })
        }
    }

    public static func windowServer(in processes: [ProcessSample]) -> ProcessSample? {
        processes.first { process in
            process.name == "WindowServer" && process.path?.hasPrefix("/System/") == true
        }
    }
}

public struct LocalNetworkStatus: Sendable {
    public struct Interface: Sendable, Identifiable {
        public let name: String
        public var isUp: Bool
        public var isLoopback: Bool
        public var hasIPv4 = false
        public var hasIPv6 = false
        public var id: String { name }
    }

    public let interfaces: [Interface]?
    public let primaryIPv4Interface: String?
    public let primaryIPv6Interface: String?
    public let dnsServerCount: Int?
    public let configuredProxyModes: [String]?
}

/// Inventário local. Nenhuma conexão é aberta para medir latência ou alcance.
public enum NetworkProbe {
    public static func read() -> LocalNetworkStatus {
        let store = SCDynamicStoreCreate(nil, "DebloatCore.NetworkProbe" as CFString, nil, nil)
        func state(_ entity: String) -> [String: Any]? {
            guard let store else { return nil }
            return SCDynamicStoreCopyValue(store, ("State:/Network/Global/" + entity) as CFString) as? [String: Any]
        }
        let proxies = store.flatMap { SCDynamicStoreCopyProxies($0) as? [String: Any] }
        let proxyKeys = [("HTTP", kSCPropNetProxiesHTTPEnable), ("HTTPS", kSCPropNetProxiesHTTPSEnable),
                         ("SOCKS", kSCPropNetProxiesSOCKSEnable), ("PAC", kSCPropNetProxiesProxyAutoConfigEnable),
                         ("WPAD", kSCPropNetProxiesProxyAutoDiscoveryEnable)]
        let proxyModes = proxies.map { values in
            proxyKeys.compactMap { name, key in
                (values[key as String] as? NSNumber)?.boolValue == true ? name : nil
            }
        }
        let dns = state("DNS")?[kSCPropNetDNSServerAddresses as String] as? [String]
        return LocalNetworkStatus(interfaces: interfaces(),
            primaryIPv4Interface: state("IPv4")?[kSCDynamicStorePropNetPrimaryInterface as String] as? String,
            primaryIPv6Interface: state("IPv6")?[kSCDynamicStorePropNetPrimaryInterface as String] as? String,
            dnsServerCount: dns?.count, configuredProxyModes: proxyModes)
    }

    private static func interfaces() -> [LocalNetworkStatus.Interface]? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return nil }
        guard let first else { return [] }
        defer { freeifaddrs(first) }
        var current: UnsafeMutablePointer<ifaddrs>? = first
        var byName: [String: LocalNetworkStatus.Interface] = [:]
        while let address = current?.pointee {
            current = address.ifa_next
            guard let pointer = address.ifa_name, let name = String(validatingUTF8: pointer) else { continue }
            var item = byName[name] ?? .init(name: name, isUp: false, isLoopback: false)
            item.isUp = item.isUp || (address.ifa_flags & UInt32(IFF_UP)) != 0
            item.isLoopback = item.isLoopback || (address.ifa_flags & UInt32(IFF_LOOPBACK)) != 0
            if let family = address.ifa_addr.map({ Int32($0.pointee.sa_family) }) {
                if family == AF_INET { item.hasIPv4 = true }
                if family == AF_INET6 { item.hasIPv6 = true }
            }
            byName[name] = item
        }
        return byName.values.sorted { $0.name < $1.name }
    }
}
