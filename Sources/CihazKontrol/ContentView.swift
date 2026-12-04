import CihazKontrolCore
import SwiftUI

struct ContentView: View {
    @Bindable var model: InspectionModel

    var body: some View {
        Group {
            if let device = model.device, model.phase == .ready {
                ReportView(model: model, device: device)
            } else {
                StatusView(phase: model.phase)
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button("Yeniden Tara", systemImage: "arrow.clockwise") { model.rescan() }
                    .help("Cihazı yeniden oku (⌘R)")
                Button("Raporu Kopyala", systemImage: "doc.on.doc") { model.copyReport() }
                    .help("Raporu metin olarak panoya kopyala (⇧⌘C)")
                    .disabled(model.device == nil)
                Button("PDF Kaydet", systemImage: "square.and.arrow.down") { model.savePDF() }
                    .help("Raporu PDF olarak kaydet (⌘S)")
                    .disabled(model.device == nil)
            }
        }
        .overlay(alignment: .bottom) {
            if let notice = model.copiedNotice {
                Text(notice)
                    .font(.callout)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 16)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.copiedNotice)
    }
}

// MARK: - Waiting and error states

private struct StatusView: View {
    let phase: InspectionModel.Phase

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title)
                .font(.title2.weight(.semibold))
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
                .frame(maxWidth: 420)
            if phase == .reading {
                ProgressView().controlSize(.small).padding(.top, 4)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch phase {
        case .toolsMissing: return "wrench.and.screwdriver"
        case .needsTrust, .locked: return "lock.iphone"
        case .failed: return "exclamationmark.triangle"
        default: return "cable.connector"
        }
    }

    private var title: String {
        switch phase {
        case .toolsMissing: return "Bir araç eksik"
        case .waiting: return "iPhone'u kabloyla bağla"
        case .reading: return "Cihaz okunuyor"
        case .needsTrust: return "Telefonda \"Güven\"e dokun"
        case .locked: return "Telefonun kilidini aç"
        case .failed: return "Cihaz okunamadı"
        case .ready: return ""
        }
    }

    private var message: String {
        switch phase {
        case .toolsMissing:
            return "Terminal'de şunu çalıştırıp uygulamayı yeniden aç:\nbrew install libimobiledevice"
        case .waiting:
            return "Bağlanınca kontrol kendiliğinden başlar. Veriler bu Mac'ten dışarı çıkmaz."
        case .reading:
            return "Birkaç saniye sürer."
        case .needsTrust:
            return "Ekranda \"Bu bilgisayara güvenilsin mi?\" sorusu çıkar. Güven'e dokunup parolayı gir; kontrol kendiliğinden devam eder."
        case .locked:
            return "Satıcıdan ekran kilidini açmasını iste; kontrol kendiliğinden devam eder."
        case .failed(let detail):
            return "\(detail)\nKabloyu çıkarıp tak ya da ⌘R ile yeniden dene."
        case .ready:
            return ""
        }
    }
}

// MARK: - Report

private struct ReportView: View {
    @Bindable var model: InspectionModel
    let device: DeviceSnapshot

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if !model.isConnected {
                    Label("Telefon bağlı değil; son okunan rapor gösteriliyor. Başka bir telefon bağlanınca cevaplar sıfırlanır.",
                          systemImage: "cable.connector.slash")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VerdictBanner(verdict: model.verdict)

                ForEach(FindingGroup.allCases, id: \.self) { group in
                    let findings = model.cableFindings.filter { $0.group == group }
                    if !findings.isEmpty {
                        Section(title: group.rawValue) {
                            ForEach(findings) { FindingRow(finding: $0) }
                            if group == .identity { coverageRow }
                            if group == .network { btkRows }
                            if group == .battery {
                                ForEach(model.batteryEntryFindings) { FindingRow(finding: $0) }
                                BatteryEntryRow(entry: $model.batteryEntry)
                            }
                        }
                    }
                }

                Section(title: "Telefonda elle bak") {
                    ForEach(Inspector.manualChecks) { check in
                        ManualCheckRow(check: check, answer: Binding(
                            get: { model.answers[check.id] ?? .unanswered },
                            set: { model.answers[check.id] = $0 }
                        ))
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private var coverageRow: some View {
        ActionRow(
            title: "Garanti ve ilk kullanım tarihi",
            detail: "Apple bunu yalnızca kendi sitesinde gösterir. Seri no panoya kopyalanır, sayfada yapıştır.",
            buttonTitle: "Apple'da Sorgula"
        ) {
            model.copyAndOpen(device.serialNumber, url: Links.appleCoverage, notice: "Seri no kopyalandı")
        }
    }

    @ViewBuilder private var btkRows: some View {
        ForEach(model.btkFindings) { finding in
            let second = finding.id == "btk2"
            BTKRow(
                finding: finding,
                status: second ? $model.btkStatus2 : $model.btkStatus
            ) {
                model.copyAndOpen(second ? device.imei2 : device.imei, url: Links.btk, notice: "IMEI kopyalandı")
            }
        }
    }
}

private struct VerdictBanner: View {
    let verdict: Inspector.Verdict

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            SeverityIcon(severity: verdict.severity)
                .font(.system(size: 30))
            VStack(alignment: .leading, spacing: 4) {
                Text(verdict.headline)
                    .font(.title.weight(.semibold))
                Text(verdict.summary)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(verdict.severity.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Sonuç: \(verdict.headline). \(verdict.summary)")
    }
}

private struct Section<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                // Dividers between rows without knowing the row count up front.
                _VariadicView.Tree(DividedLayout()) { content }
            }
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

private struct DividedLayout: _VariadicView_MultiViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        ForEach(children) { child in
            child
            if child.id != children.last?.id { Divider().padding(.leading, 44) }
        }
    }
}

private struct FindingRow: View {
    let finding: Finding

    var body: some View {
        RowLayout(severity: finding.severity) {
            HStack(alignment: .firstTextBaseline) {
                Text(finding.title)
                Spacer(minLength: 12)
                Text(finding.value)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)
            }
            if !finding.detail.isEmpty { DetailText(finding.detail) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(finding.title): \(finding.value). \(finding.severity.spokenLabel). \(finding.detail)")
    }
}

private struct ActionRow: View {
    let title: String
    let detail: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        RowLayout(severity: .info) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                Spacer(minLength: 12)
                Button(buttonTitle, action: action)
            }
            DetailText(detail)
        }
    }
}

private struct BTKRow: View {
    let finding: Finding
    @Binding var status: BTKStatus
    let query: () -> Void

    var body: some View {
        RowLayout(severity: finding.severity) {
            HStack(alignment: .firstTextBaseline) {
                Text(finding.title)
                Spacer(minLength: 12)
                Button("e-Devlet'te Sorgula", action: query)
                    .help("IMEI'yi kopyalar ve BTK sorgu sayfasını açar")
                Picker("Sorgu sonucu", selection: $status) {
                    ForEach(BTKStatus.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                .accessibilityLabel("\(finding.title) sorgu sonucu")
            }
            DetailText(finding.detail)
        }
    }
}

/// Lets the buyer type what Settings > Battery shows so the app can compare it with the cable data.
private struct BatteryEntryRow: View {
    @Binding var entry: BatteryEntry

    var body: some View {
        RowLayout(severity: .info) {
            Text("Ayarlar'daki pil bilgilerini gir")
            DetailText("Ayarlar > Pil > Pil Sağlığı ekranında yazanları gir; kablodan okunanlarla ve cihazın diğer tarihleriyle kendiliğinden karşılaştırılır. Boş bıraktığın alan kontrol edilmez; tarih için ay ve yılı birlikte seç.")
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Üretim tarihi")
                    MonthYearPicker(label: "Üretim tarihi", value: $entry.manufacturedDraft)
                }
                GridRow {
                    Text("İlk kullanım")
                    MonthYearPicker(label: "İlk kullanım", value: $entry.firstUsedDraft)
                }
                GridRow {
                    Text("Maksimum kapasite (%)")
                    NumberField(label: "Maksimum kapasite yüzdesi", value: $entry.healthPercent, range: 1...100)
                }
                GridRow {
                    Text("Döngü sayısı")
                    NumberField(label: "Döngü sayısı", value: $entry.cycleCount, range: 0...9999)
                }
            }
            .font(.callout)
            .padding(.top, 4)
        }
    }
}

private struct MonthYearPicker: View {
    let label: String
    @Binding var value: BatteryEntry.Draft

    private static let months = ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
                                 "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]
    private static let currentYear = Calendar.current.component(.year, from: Date())

    var body: some View {
        HStack(spacing: 8) {
            Picker("\(label), ay", selection: $value.month) {
                Text("Ay").tag(Int?.none)
                ForEach(1...12, id: \.self) { Text(Self.months[$0 - 1]).tag(Int?.some($0)) }
            }
            Picker("\(label), yıl", selection: $value.year) {
                Text("Yıl").tag(Int?.none)
                ForEach((2015...Self.currentYear).reversed(), id: \.self) { Text(String($0)).tag(Int?.some($0)) }
            }
        }
        .labelsHidden()
        .fixedSize()
    }
}

private struct NumberField: View {
    let label: String
    @Binding var value: Int?
    let range: ClosedRange<Int>

    var body: some View {
        TextField(label, value: Binding(
            get: { value },
            set: { value = $0.flatMap { range.contains($0) ? $0 : nil } }
        ), format: .number.grouping(.never))
            .textFieldStyle(.roundedBorder)
            .frame(width: 80)
            .accessibilityLabel(label)
    }
}

private struct ManualCheckRow: View {
    let check: ManualCheck
    @Binding var answer: ManualCheck.Answer

    var body: some View {
        RowLayout(severity: Inspector.manualFinding(check, answer: answer).severity) {
            HStack(alignment: .firstTextBaseline) {
                Text(check.title)
                Spacer(minLength: 12)
                Picker(check.title, selection: $answer) {
                    Text("Bakılmadı").tag(ManualCheck.Answer.unanswered)
                    Text("Tamam").tag(ManualCheck.Answer.passed)
                    Text("Sorunlu").tag(ManualCheck.Answer.failed)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            DetailText(check.instruction)
        }
    }
}

private struct RowLayout<Content: View>: View {
    let severity: Severity
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            SeverityIcon(severity: severity)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 4) { content }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

private struct DetailText: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct SeverityIcon: View {
    let severity: Severity

    var body: some View {
        Image(systemName: severity.symbol)
            .foregroundStyle(severity.tint)
            .accessibilityLabel(severity.spokenLabel)
    }
}

// Each level has its own shape as well as its own colour, so it reads without colour vision.
private extension Severity {
    var symbol: String {
        switch self {
        case .ok: return "checkmark.circle.fill"
        case .info: return "info.circle"
        case .pending: return "questionmark.circle"
        case .warning: return "exclamationmark.triangle.fill"
        case .critical: return "xmark.octagon.fill"
        }
    }

    var tint: Color {
        switch self {
        case .ok: return .green
        case .info: return .secondary
        case .pending: return .blue
        case .warning: return .orange
        case .critical: return .red
        }
    }

    var spokenLabel: String {
        switch self {
        case .ok: return "Sorun yok"
        case .info: return "Bilgi"
        case .pending: return "Kontrol bekliyor"
        case .warning: return "Uyarı"
        case .critical: return "Ciddi sorun"
        }
    }
}
