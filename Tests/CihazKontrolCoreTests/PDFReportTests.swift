import PDFKit
import XCTest
@testable import CihazKontrolCore

final class PDFReportTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 1_790_000_000)
    private let device = DeviceSnapshot(productType: "iPhone15,4", regionInfo: "TU/A", serialNumber: "SERIAL1234",
                                        imei: "490154203237518", findMyEnabled: true)

    private var findings: [Finding] {
        Inspector.findings(for: device, now: date)
            + Inspector.manualChecks.map { Inspector.manualFinding($0, answer: .unanswered) }
    }

    private func text(_ data: Data) -> String {
        PDFDocument(data: data)?.string ?? ""
    }

    func testContainsDeviceVerdictFindingsAndDetails() {
        let output = text(PDFReport.data(device: device, findings: findings, date: date))
        for expected in ["SERIAL1234", "490154203237518", "iPhone 15", "Bu haliyle alma",
                         "Türkiye'de kullanım", "Telefonda elle bak", "Kendi SIM'inle arama yaptın",
                         "Ciddi sorun", "Aktivasyon kilidi", "garanti etmez"] {
            // Find My is on, so its detail mentions the seller's account.
            let needle = expected == "Aktivasyon kilidi" ? "Satıcı hesaptan çıkıp" : expected
            XCTAssertTrue(output.contains(needle), "missing: \(needle)")
        }
    }

    func testLongReportsContinueOnMorePagesWithoutLosingRows() {
        let many = (1...80).map {
            Finding(id: "f\($0)", group: .parts, title: "Satır \($0)", value: "Değer", detail: "Açıklama metni.", severity: .info)
        }
        let data = PDFReport.data(device: device, findings: many, date: date)
        XCTAssertGreaterThan(PDFDocument(data: data)?.pageCount ?? 0, 1)
        XCTAssertTrue(text(data).contains("Satır 80"))
    }

    func testFileNameHasModelAndDayButNoSerial() {
        let name = PDFReport.fileName(device: device, date: date)
        XCTAssertTrue(name.hasPrefix("Cihaz Kontrol - iPhone 15 - 2026-09-"))
        XCTAssertTrue(name.hasSuffix(".pdf"))
        XCTAssertFalse(name.contains("SERIAL1234"))
        XCTAssertFalse(PDFReport.fileName(device: DeviceSnapshot(productType: "a/b:c"), date: date).contains("/"))
    }
}
