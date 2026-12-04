import XCTest
@testable import CihazKontrolCore

final class InspectorTests: XCTestCase {
    private func finding(_ id: String, in device: DeviceSnapshot) -> Finding? {
        Inspector.findings(for: device, now: Date(timeIntervalSince1970: 1_790_000_000)).first { $0.id == id }
    }

    func testIMEILuhn() {
        XCTAssertTrue(IMEI.isValid("490154203237518"))
        XCTAssertFalse(IMEI.isValid("490154203237519"))
        XCTAssertFalse(IMEI.isValid("49015420323751"))
        XCTAssertFalse(IMEI.isValid("49015420323751a"))
    }

    func testModelOrigin() {
        XCTAssertEqual(Catalog.origin(forModelNumber: "MQC22"), .retail)
        XCTAssertEqual(Catalog.origin(forModelNumber: "NQC22"), .replacement)
        XCTAssertEqual(Catalog.origin(forModelNumber: "FQC22"), .refurbished)
        XCTAssertEqual(finding("origin", in: DeviceSnapshot(modelNumber: "NQC22"))?.severity, .warning)
    }

    func testRegion() {
        XCTAssertEqual(finding("region", in: DeviceSnapshot(regionInfo: "TU/A"))?.severity, .ok)
        let japan = finding("region", in: DeviceSnapshot(regionInfo: "J/A"))
        XCTAssertEqual(japan?.severity, .warning)
        XCTAssertTrue(japan?.value.contains("Japonya") ?? false)
        XCTAssertEqual(finding("region", in: DeviceSnapshot())?.severity, .warning)
    }

    func testESIMOnlyUSModels() {
        XCTAssertTrue(Catalog.isESIMOnly(productType: "iPhone15,2", regionCode: "LL"))
        XCTAssertTrue(Catalog.isESIMOnly(productType: "iPhone14,7", regionCode: "LL"))
        XCTAssertFalse(Catalog.isESIMOnly(productType: "iPhone14,5", regionCode: "LL"))
        XCTAssertFalse(Catalog.isESIMOnly(productType: "iPhone15,2", regionCode: "TU"))
    }

    func testFindMyBlocksPurchase() {
        XCTAssertEqual(finding("findmy", in: DeviceSnapshot(findMyEnabled: true))?.severity, .critical)
        XCTAssertEqual(finding("findmy", in: DeviceSnapshot(findMyEnabled: false))?.severity, .ok)
        XCTAssertEqual(finding("findmy", in: DeviceSnapshot())?.severity, .pending)
    }

    func testBatteryHealthAndReplacementHint() {
        let worn = DeviceSnapshot(productType: "iPhone10,3",
                                  battery: .init(cycleCount: 1811, designCapacity: 2701, fullChargeCapacity: 2026))
        XCTAssertEqual(finding("battery", in: worn)?.value, "%75")
        XCTAssertEqual(finding("battery", in: worn)?.severity, .warning)
        XCTAssertEqual(finding("cycles", in: worn)?.severity, .warning)

        let swapped = DeviceSnapshot(productType: "iPhone10,3",
                                     battery: .init(cycleCount: 40, designCapacity: 2701, fullChargeCapacity: 2701))
        XCTAssertTrue(finding("cycles", in: swapped)?.detail.contains("değişmiş") ?? false)
    }

    func testBatteryParsingUsesRawCapacity() {
        let registry: [String: Any] = ["IORegistry": [
            "CycleCount": 12, "DesignCapacity": 3000, "MaxCapacity": 100, "AppleRawMaxCapacity": 2700,
        ]]
        let battery = SnapshotParser.battery(from: registry)
        XCTAssertEqual(battery?.healthPercent, 90)
        XCTAssertNil(SnapshotParser.battery(from: [:]))
    }

    func testMissingOrInvalidIMEI() {
        XCTAssertEqual(finding("imei", in: DeviceSnapshot())?.severity, .critical)
        XCTAssertEqual(finding("imei", in: DeviceSnapshot(imei: "123456789012345"))?.severity, .critical)
        XCTAssertEqual(finding("imei", in: DeviceSnapshot(imei: "490154203237518"))?.severity, .info)
    }

    func testSerialProductionDate() {
        // 4th character V = second half of 2017, 5th character 5 = week 5 of that half.
        let date = SerialNumber.productionDate(serial: "F2LV5ABCJCL6", releaseYear: 2017)
        XCTAssertEqual(date, .init(year: 2017, week: 31))
        // Same code on a 2020 model belongs to the next decade.
        XCTAssertEqual(SerialNumber.productionDate(serial: "F2LD5ABCJCL6", releaseYear: 2020)?.year, 2020)
        XCTAssertNil(SerialNumber.productionDate(serial: "K7QW2X9L4M", releaseYear: 2022))
    }

    func testBTKOutcomes() {
        func severity(_ status: BTKStatus) -> Severity {
            Inspector.btkFinding(id: "btk", title: "BTK", status: status, regionCode: "J").severity
        }
        XCTAssertEqual(severity(.notChecked), .pending)
        XCTAssertEqual(severity(.registered), .ok)
        for status in [BTKStatus.unregistered, .temporary, .cloned, .lostOrStolen] {
            XCTAssertEqual(severity(status), .critical)
        }
    }

    func testVerdictPriority() {
        let ok = Finding(id: "a", group: .identity, title: "A", value: "", severity: .ok)
        let pending = Finding(id: "b", group: .identity, title: "B", value: "", severity: .pending)
        let warning = Finding(id: "c", group: .identity, title: "C", value: "", severity: .warning)
        let critical = Finding(id: "d", group: .identity, title: "D", value: "", severity: .critical)

        XCTAssertEqual(Inspector.verdict(for: [ok]).severity, .ok)
        XCTAssertEqual(Inspector.verdict(for: [ok, warning]).severity, .warning)
        XCTAssertEqual(Inspector.verdict(for: [ok, warning, pending]).severity, .pending)
        XCTAssertEqual(Inspector.verdict(for: [ok, warning, pending, critical]).severity, .critical)
    }

    func testPartDateCode() {
        XCTAssertEqual(PartSerial.productionDate(serial: "F8Y1297ABCDEFGHIJ", releaseYear: 2017, currentYear: 2026),
                       .init(year: 2021, week: 29))
        // Digit 8 cannot be 2028 yet, so it is 2018.
        XCTAssertEqual(PartSerial.productionDate(serial: "DNL8105XXXX", releaseYear: 2017, currentYear: 2026)?.year, 2018)
        XCTAssertNil(PartSerial.productionDate(serial: "DNL1605XXXX", releaseYear: 2017, currentYear: 2026)) // week 60
        XCTAssertNil(PartSerial.productionDate(serial: "DNLA105XXXX", releaseYear: 2017, currentYear: 2026))
    }

    func testPartNewerThanPhoneIsFlagged() {
        // Phone serial decodes to 2017 week 31; the battery is from 2021, the camera from 2017.
        let device = DeviceSnapshot(productType: "iPhone10,3", serialNumber: "F2LV5ABCJCL6", parts: [
            .init(name: "Pil", serial: "F8Y1297ABCDEFGHIJ"),
            .init(name: "Arka kamera", serial: "DNL7305XXXX"),
        ])
        XCTAssertEqual(finding("part-Pil", in: device)?.severity, .warning)
        XCTAssertEqual(finding("part-Arka kamera", in: device)?.severity, .info)
    }

    func testBatteryFirstUseEstimate() {
        // now = 2026-09-21; 8766 hours is one year back. Phone built 2017 week 31 -> battery started far later.
        let device = DeviceSnapshot(productType: "iPhone10,3", serialNumber: "F2LV5ABCJCL6",
                                    battery: .init(totalOperatingHours: 8766))
        let late = finding("battery-first-use", in: device)
        XCTAssertEqual(late?.value, "Eylül 2025")
        XCTAssertEqual(late?.severity, .warning)

        // Nine years of use lines up with the build date: no warning.
        let original = DeviceSnapshot(productType: "iPhone10,3", serialNumber: "F2LV5ABCJCL6",
                                      battery: .init(totalOperatingHours: 78_000))
        XCTAssertEqual(finding("battery-first-use", in: original)?.severity, .info)
        XCTAssertNil(finding("battery-first-use", in: DeviceSnapshot(battery: .init(cycleCount: 5))))
    }

    func testNewModelsPointToSettingsForBatteryDates() {
        let modern = DeviceSnapshot(productType: "iPhone15,4", battery: .init(cycleCount: 583))
        XCTAssertEqual(finding("battery-dates", in: modern)?.severity, .info)
        XCTAssertNil(finding("battery-dates", in: DeviceSnapshot(productType: "iPhone10,3", battery: .init(cycleCount: 5))))
    }

    // MARK: Typed battery values

    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    /// iPhone 15 with random serial; newest camera module is from 2024 week 3 (January 2024).
    private let modern = DeviceSnapshot(
        productType: "iPhone15,4", serialNumber: "K7QW2X9L4M",
        battery: .init(cycleCount: 583, designCapacity: 3349, fullChargeCapacity: 2981),
        parts: [.init(name: "Arka kamera", serial: "DNL4035XXXX"), .init(name: "Face ID kamerası", serial: "DNM3455XXXX")]
    )

    private func entryFinding(_ id: String, _ entry: BatteryEntry) -> Finding? {
        Inspector.batteryEntryFindings(entry, device: modern, now: now).first { $0.id == id }
    }

    func testTypedHealthAndCyclesAreCompared() {
        XCTAssertEqual(entryFinding("entry-health", .init(healthPercent: 89))?.severity, .ok)
        XCTAssertEqual(entryFinding("entry-health", .init(healthPercent: 100))?.severity, .warning)
        XCTAssertEqual(entryFinding("entry-cycles", .init(cycleCount: 584))?.severity, .ok)
        XCTAssertEqual(entryFinding("entry-cycles", .init(cycleCount: 120))?.severity, .warning)
        XCTAssertTrue(Inspector.batteryEntryFindings(.init(), device: modern, now: now).isEmpty)
    }

    func testTypedBatteryDates() {
        // Original battery: made shortly before the phone, used right after.
        let original = BatteryEntry(manufactured: .init(year: 2023, month: 12), firstUsed: .init(year: 2024, month: 3))
        XCTAssertEqual(entryFinding("entry-dates", original)?.severity, .ok)

        // Battery made a year after the newest camera module: fitted later.
        let replaced = BatteryEntry(manufactured: .init(year: 2025, month: 2), firstUsed: .init(year: 2025, month: 4))
        XCTAssertEqual(entryFinding("entry-dates", replaced)?.severity, .warning)

        // First use before manufacture is a typo, and a long shelf gap is suspicious.
        let impossible = BatteryEntry(manufactured: .init(year: 2024, month: 3), firstUsed: .init(year: 2024, month: 1))
        XCTAssertEqual(entryFinding("entry-dates", impossible)?.severity, .warning)
        let shelved = BatteryEntry(manufactured: .init(year: 2023, month: 11), firstUsed: .init(year: 2024, month: 11))
        XCTAssertEqual(entryFinding("entry-dates", shelved)?.severity, .warning)
    }

    func testPartsWithoutDateCodeAreStillListed() {
        let device = DeviceSnapshot(productType: "iPhone15,4", parts: [
            .init(name: "Ön kamera", serial: "F0WH2D0ABCDEFGHIJK"),
            .init(name: "Pil", serial: "F8YH2MAABCDEFGHIJK"),
        ])
        XCTAssertEqual(finding("part-Ön kamera", in: device)?.value, "Tarih okunamadı")
        XCTAssertNil(finding("part-Pil", in: device))
    }
}
