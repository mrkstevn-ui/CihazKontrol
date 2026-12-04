import AppKit
import CihazKontrolCore
import Observation

@MainActor
@Observable
final class InspectionModel {
    enum Phase: Equatable {
        case toolsMissing
        case waiting
        case reading
        case needsTrust
        case locked
        case failed(String)
        case ready
    }

    private(set) var phase: Phase = .waiting
    private(set) var device: DeviceSnapshot?
    private(set) var copiedNotice: String?

    var btkStatus: BTKStatus = .notChecked
    var btkStatus2: BTKStatus = .notChecked
    var answers: [String: ManualCheck.Answer] = [:]
    var batteryEntry = BatteryEntry()

    private let reader = DeviceReader()
    private var currentUDID: String?
    private var pollTask: Task<Void, Never>?

    // MARK: Derived

    var cableFindings: [Finding] { device.map { Inspector.findings(for: $0) } ?? [] }

    var btkFindings: [Finding] {
        guard let device, !device.imei.isEmpty else { return [] }
        var result = [Inspector.btkFinding(id: "btk", title: "BTK kaydı", status: btkStatus, regionCode: device.regionCode)]
        if !device.imei2.isEmpty {
            result[0] = Inspector.btkFinding(id: "btk", title: "BTK kaydı (IMEI 1)", status: btkStatus, regionCode: device.regionCode)
            result.append(Inspector.btkFinding(id: "btk2", title: "BTK kaydı (IMEI 2)", status: btkStatus2, regionCode: device.regionCode))
        }
        return result
    }

    var manualFindings: [Finding] {
        Inspector.manualChecks.map { Inspector.manualFinding($0, answer: answers[$0.id] ?? .unanswered) }
    }

    var batteryEntryFindings: [Finding] {
        device.map { Inspector.batteryEntryFindings(batteryEntry, device: $0) } ?? []
    }

    var allFindings: [Finding] { cableFindings + batteryEntryFindings + btkFindings + manualFindings }

    var verdict: Inspector.Verdict { Inspector.verdict(for: allFindings) }

    // MARK: Lifecycle

    func start() {
        guard pollTask == nil else { return }
        guard reader != nil else {
            phase = .toolsMissing
            return
        }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.poll()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func rescan() {
        currentUDID = nil
        Task { await poll() }
    }

    private func poll() async {
        guard let reader else { return }
        let udid = await Task.detached { reader.connectedDevice() }.value

        guard let udid else {
            if currentUDID != nil || phase != .waiting { reset() }
            return
        }
        // Keep retrying while the phone still has to be unlocked or trusted.
        let retry = phase == .needsTrust || phase == .locked
        guard udid != currentUDID || retry else { return }

        if udid != currentUDID { reset() }
        currentUDID = udid
        if !retry { phase = .reading }

        let result = await Task.detached { Result { try reader.read(udid: udid) } }.value
        guard currentUDID == udid else { return }
        switch result {
        case .success(let snapshot):
            device = snapshot
            phase = .ready
        case .failure(DeviceReader.ReadError.needsTrust):
            phase = .needsTrust
        case .failure(DeviceReader.ReadError.locked):
            phase = .locked
        case .failure(DeviceReader.ReadError.failed(let message)):
            phase = .failed(message)
        case .failure:
            phase = .failed("Cihaz okunamadı.")
        }
    }

    private func reset() {
        currentUDID = nil
        device = nil
        btkStatus = .notChecked
        btkStatus2 = .notChecked
        answers = [:]
        batteryEntry = BatteryEntry()
        phase = .waiting
    }

    // MARK: Actions

    /// Copies the number and opens the official query page; the number itself is never sent anywhere by the app.
    func copyAndOpen(_ value: String, url: String, notice: String) {
        copy(value, notice: notice)
        if let url = URL(string: url) { NSWorkspace.shared.open(url) }
    }

    func copyReport() {
        guard let device else { return }
        copy(Inspector.reportText(device: device, findings: allFindings), notice: "Rapor panoya kopyalandı")
    }

    func copy(_ value: String, notice: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        copiedNotice = notice
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            if copiedNotice == notice { copiedNotice = nil }
        }
    }
}

enum Links {
    static let btk = "https://www.turkiye.gov.tr/imei-sorgulama"
    static let appleCoverage = "https://checkcoverage.apple.com/"
}
