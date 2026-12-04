import Foundation

/// Everything read from the phone over the cable, already reduced to the fields the checks use.
public struct DeviceSnapshot: Equatable, Sendable {
    public struct Battery: Equatable, Sendable {
        public var cycleCount: Int?
        public var designCapacity: Int?
        /// Current full-charge capacity in mAh (not the 0–100 gauge value).
        public var fullChargeCapacity: Int?
        /// Hours the battery has been powered since it was first used.
        public var totalOperatingHours: Int?

        public init(cycleCount: Int? = nil, designCapacity: Int? = nil, fullChargeCapacity: Int? = nil, totalOperatingHours: Int? = nil) {
            self.totalOperatingHours = totalOperatingHours
            self.cycleCount = cycleCount
            self.designCapacity = designCapacity
            self.fullChargeCapacity = fullChargeCapacity
        }

        /// Battery health as a percentage of the design capacity, capped at 100.
        public var healthPercent: Int? {
            guard let full = fullChargeCapacity, let design = designCapacity, design > 0, full > 0 else { return nil }
            return min(100, Int((Double(full) / Double(design) * 100).rounded()))
        }
    }

    /// A replaceable part that reports its own serial number (battery, camera modules).
    public struct Part: Equatable, Sendable {
        public var name: String
        public var serial: String

        public init(name: String, serial: String) {
            self.name = name
            self.serial = serial
        }
    }

    public var productType: String
    public var modelNumber: String
    public var regionInfo: String
    public var serialNumber: String
    public var imei: String
    public var imei2: String
    public var activationState: String
    public var osVersion: String
    public var simStatus: String
    public var passwordProtected: Bool?
    public var findMyEnabled: Bool?
    public var totalDiskBytes: Int64?
    public var battery: Battery?
    public var parts: [Part]

    public init(
        productType: String = "", modelNumber: String = "", regionInfo: String = "",
        serialNumber: String = "", imei: String = "", imei2: String = "",
        activationState: String = "", osVersion: String = "", simStatus: String = "",
        passwordProtected: Bool? = nil, findMyEnabled: Bool? = nil,
        totalDiskBytes: Int64? = nil, battery: Battery? = nil, parts: [Part] = []
    ) {
        self.parts = parts
        self.productType = productType
        self.modelNumber = modelNumber
        self.regionInfo = regionInfo
        self.serialNumber = serialNumber
        self.imei = imei
        self.imei2 = imei2
        self.activationState = activationState
        self.osVersion = osVersion
        self.simStatus = simStatus
        self.passwordProtected = passwordProtected
        self.findMyEnabled = findMyEnabled
        self.totalDiskBytes = totalDiskBytes
        self.battery = battery
    }

    /// Region code without the "/A" suffix, e.g. "TU", "LL", "J".
    public var regionCode: String {
        regionInfo.split(separator: "/").first.map(String.init)?.uppercased() ?? ""
    }
}

/// Builds a snapshot from the property lists the device tools return.
public enum SnapshotParser {
    public static func plist(from data: Data) -> [String: Any] {
        (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] ?? [:]
    }

    public static func snapshot(
        lockdown: [String: Any],
        diskUsage: [String: Any] = [:],
        findMy: [String: Any] = [:],
        batteryRegistry: [String: Any] = [:],
        cameraRegistry: [String: Any] = [:]
    ) -> DeviceSnapshot {
        func text(_ key: String) -> String { (lockdown[key] as? String) ?? "" }

        return DeviceSnapshot(
            productType: text("ProductType"),
            modelNumber: text("ModelNumber"),
            regionInfo: text("RegionInfo"),
            serialNumber: text("SerialNumber"),
            imei: text("InternationalMobileEquipmentIdentity"),
            imei2: text("InternationalMobileEquipmentIdentity2"),
            activationState: text("ActivationState"),
            osVersion: text("ProductVersion"),
            simStatus: text("SIMStatus"),
            passwordProtected: lockdown["PasswordProtected"] as? Bool,
            findMyEnabled: findMy["IsAssociated"] as? Bool,
            totalDiskBytes: (diskUsage["TotalDiskCapacity"] as? NSNumber)?.int64Value,
            battery: battery(from: batteryRegistry),
            parts: parts(batteryRegistry: batteryRegistry, cameraRegistry: cameraRegistry)
        )
    }

    private static let cameraParts: [(key: String, name: String)] = [
        ("BackCameraModuleSerialNumString", "Arka kamera"),
        ("BackSuperWideCameraModuleSerialNumString", "Arka ultra geniş kamera"),
        ("BackTeleCameraModuleSerialNumString", "Arka tele kamera"),
        ("FrontCameraModuleSerialNumString", "Ön kamera"),
        ("FrontIRCameraModuleSerialNumString", "Face ID kamerası"),
        ("FrontIRStructuredLightProjectorSerialNumString", "Face ID projektörü"),
    ]

    static func parts(batteryRegistry: [String: Any], cameraRegistry: [String: Any]) -> [DeviceSnapshot.Part] {
        var result: [DeviceSnapshot.Part] = []
        let battery = (batteryRegistry["IORegistry"] as? [String: Any]) ?? batteryRegistry
        if let serial = battery["Serial"] as? String, !serial.isEmpty {
            result.append(.init(name: "Pil", serial: serial))
        }
        let camera = (cameraRegistry["IORegistry"] as? [String: Any]) ?? cameraRegistry
        for part in cameraParts {
            if let serial = camera[part.key] as? String, !serial.isEmpty {
                result.append(.init(name: part.name, serial: serial))
            }
        }
        return result
    }

    static func battery(from registry: [String: Any]) -> DeviceSnapshot.Battery? {
        let entry = (registry["IORegistry"] as? [String: Any]) ?? registry
        guard !entry.isEmpty else { return nil }
        let nested = entry["BatteryData"] as? [String: Any] ?? [:]
        func number(_ key: String) -> Int? {
            ((entry[key] ?? nested[key]) as? NSNumber)?.intValue
        }
        // "MaxCapacity" is a 0–100 gauge on modern iOS, so the mAh figures come from the raw keys.
        let battery = DeviceSnapshot.Battery(
            cycleCount: number("CycleCount"),
            designCapacity: number("DesignCapacity"),
            fullChargeCapacity: number("AppleRawMaxCapacity") ?? number("NominalChargeCapacity"),
            totalOperatingHours: ((nested["LifetimeData"] as? [String: Any])?["TotalOperatingTime"] as? NSNumber)?.intValue
        )
        return battery == DeviceSnapshot.Battery() ? nil : battery
    }
}
