/// What belongs to the phone being inspected: the last reading plus everything the buyer entered.
public struct InspectionSession: Equatable, Sendable {
    public private(set) var udid: String?
    public private(set) var isConnected = false
    public var device: DeviceSnapshot?
    public var btkStatus: BTKStatus = .notChecked
    public var btkStatus2: BTKStatus = .notChecked
    public var answers: [String: ManualCheck.Answer] = [:]
    public var batteryEntry = BatteryEntry()

    public init() {}

    /// Only a different phone starts a clean sheet; replugging the same one keeps the buyer's answers.
    public mutating func connected(_ udid: String) {
        if udid != self.udid {
            self = InspectionSession()
            self.udid = udid
        }
        isConnected = true
    }

    /// The report stays: the buyer often unplugs the phone to do the manual checks.
    public mutating func disconnected() {
        isConnected = false
    }
}
