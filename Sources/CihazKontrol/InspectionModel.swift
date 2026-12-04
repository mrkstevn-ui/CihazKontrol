import AppKit
import CihazKontrolCore
import Observation
import UniformTypeIdentifiers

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
    private(set) var session = InspectionSession()
    private(set) var copiedNotice: String?

    private let reader = DeviceReader()
    private var pollTask: Task<Void, Never>?
    private var isPolling = false
    private var needsReread = false

    var device: DeviceSnapshot? { session.device }
    var isConnected: Bool { session.isConnected }

    var btkStatus: BTKStatus {
        get { session.btkStatus }
        set { session.btkStatus = newValue }
    }
    var btkStatus2: BTKStatus {
        get { session.btkStatus2 }
        set { session.btkStatus2 = newValue }
    }
    var answers: [String: ManualCheck.Answer] {
        get { session.answers }
        set { session.answers = newValue }
    }
    var batteryEntry: BatteryEntry {
        get { session.batteryEntry }
        set { session.batteryEntry = newValue }
    }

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
        needsReread = true
        Task { await poll() }
    }

    private func poll() async {
        // The timer and ⌘R both land here; one read at a time.
        guard let reader, !isPolling else { return }
        isPolling = true
        defer { isPolling = false }

        let udid = await Task.detached { reader.connectedDevice() }.value

        guard let udid else {
            session.disconnected()
            needsReread = false
            phase = session.device == nil ? .waiting : .ready
            return
        }
        let isNewPhone = udid != session.udid
        let wasUnplugged = !session.isConnected
        let forced = needsReread
        session.connected(udid)

        // Keep retrying while the phone still has to be unlocked or trusted.
        let retry = !isNewPhone && (phase == .needsTrust || phase == .locked)
        // Replugging reads again, so changes made meanwhile (e.g. Find My turned off) show up.
        guard isNewPhone || wasUnplugged || forced || retry else { return }
        needsReread = false
        if !retry, forced || session.device == nil { phase = .reading }

        let result = await Task.detached { Result { try reader.read(udid: udid) } }.value
        switch result {
        case .success(let snapshot):
            session.device = snapshot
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

    /// Saves the report where the buyer chooses; nothing is written without that choice.
    func savePDF() {
        guard let device else { return }
        let date = Date()
        // Render now: the phone on the cable may change while the panel is open.
        let data = PDFReport.data(device: device, findings: allFindings, date: date)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = PDFReport.fileName(device: device, date: date)
        panel.message = "Rapor seri numarasını ve IMEI'yi içerir; paylaşırken dikkat et."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try data.write(to: url, options: .atomic)
            show("PDF kaydedildi")
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    func copy(_ value: String, notice: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        show(notice)
    }

    private func show(_ notice: String) {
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
