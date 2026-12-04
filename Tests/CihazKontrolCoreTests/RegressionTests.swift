import XCTest
@testable import CihazKontrolCore

final class SessionTests: XCTestCase {
    private func filledSession() -> InspectionSession {
        var session = InspectionSession()
        session.connected("phone-A")
        session.device = DeviceSnapshot(serialNumber: "A")
        session.btkStatus = .registered
        session.btkStatus2 = .registered
        session.answers = ["own-sim": .passed]
        session.batteryEntry.healthPercent = 90
        return session
    }

    func testUnpluggingKeepsReportAndAnswers() {
        var session = filledSession()
        session.disconnected()
        XCTAssertFalse(session.isConnected)
        XCTAssertNotNil(session.device)
        XCTAssertEqual(session.btkStatus, .registered)
        XCTAssertEqual(session.btkStatus2, .registered)
        XCTAssertEqual(session.answers["own-sim"], .passed)
        XCTAssertEqual(session.batteryEntry.healthPercent, 90)
    }

    func testReconnectingSamePhoneKeepsAnswers() {
        var session = filledSession()
        session.disconnected()
        session.connected("phone-A")
        XCTAssertTrue(session.isConnected)
        XCTAssertEqual(session.answers["own-sim"], .passed)
    }

    func testDifferentPhoneStartsClean() {
        var session = filledSession()
        session.disconnected()
        session.connected("phone-B")
        XCTAssertEqual(session.udid, "phone-B")
        XCTAssertNil(session.device)
        XCTAssertEqual(session.btkStatus, .notChecked)
        XCTAssertEqual(session.btkStatus2, .notChecked)
        XCTAssertTrue(session.answers.isEmpty)
        XCTAssertEqual(session.batteryEntry, BatteryEntry())
    }
}

final class BatteryDraftTests: XCTestCase {
    func testMonthAloneIsNotADate() {
        var entry = BatteryEntry()
        entry.manufacturedDraft.month = 3
        XCTAssertNil(entry.manufactured)
        XCTAssertEqual(entry.manufacturedDraft.month, 3)
    }

    func testYearAloneIsNotADate() {
        var entry = BatteryEntry()
        entry.firstUsedDraft.year = 2024
        XCTAssertNil(entry.firstUsed)
    }

    func testMonthAndYearMakeADate() {
        var entry = BatteryEntry()
        entry.manufacturedDraft.month = 3
        entry.manufacturedDraft.year = 2024
        XCTAssertEqual(entry.manufactured, .init(year: 2024, month: 3))
        entry.manufacturedDraft.month = nil
        XCTAssertNil(entry.manufactured)
    }
}

final class NewModelTests: XCTestCase {
    func testIPhone17And18Families() {
        let expected: [String: (String, Int)] = [
            "iPhone18,1": ("iPhone 17 Pro", 2025), "iPhone18,2": ("iPhone 17 Pro Max", 2025),
            "iPhone18,3": ("iPhone 17", 2025), "iPhone18,4": ("iPhone Air", 2025),
            "iPhone18,5": ("iPhone 17e", 2026), "iPhone19,2": ("iPhone 18 Pro", 2026),
            "iPhone19,3": ("iPhone 18 Pro Max", 2026), "iPhone19,7": ("iPhone 18 Pro Max", 2026),
            "iPhone19,4": ("iPhone Duo", 2026),
        ]
        for (identifier, (name, year)) in expected {
            XCTAssertEqual(Catalog.model(for: identifier), .init(name: name, releaseYear: year), identifier)
        }
    }

    func testIPhoneAirHasNoSIMTrayAnywhere() {
        let air = DeviceSnapshot(productType: "iPhone18,4", regionInfo: "TU/A")
        let finding = Inspector.findings(for: air).first { $0.id == "esim" }
        XCTAssertNotNil(finding)
        XCTAssertFalse(finding?.detail.contains("ABD") ?? true)
    }
}
