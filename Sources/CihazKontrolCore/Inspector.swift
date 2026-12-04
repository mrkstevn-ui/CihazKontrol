import Foundation

public enum Severity: Int, Comparable, Sendable {
    case ok, info, pending, warning, critical

    public static func < (lhs: Severity, rhs: Severity) -> Bool { lhs.rawValue < rhs.rawValue }
}

public enum FindingGroup: String, CaseIterable, Sendable {
    case identity = "Cihaz"
    case network = "Türkiye'de kullanım"
    case locks = "Kilit ve hesap"
    case battery = "Pil"
    case parts = "Parça üretim tarihleri"
}

public struct Finding: Identifiable, Equatable, Sendable {
    public let id: String
    public let group: FindingGroup
    public let title: String
    public let value: String
    public let detail: String
    public let severity: Severity

    public init(id: String, group: FindingGroup, title: String, value: String, detail: String = "", severity: Severity) {
        self.id = id
        self.group = group
        self.title = title
        self.value = value
        self.detail = detail
        self.severity = severity
    }
}

/// What the buyer saw on the e-Devlet IMEI query. It cannot be read over the cable.
public enum BTKStatus: String, CaseIterable, Identifiable, Sendable {
    case notChecked, registered, unregistered, temporary, cloned, lostOrStolen

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .notChecked: return "Sorgulanmadı"
        case .registered: return "Kayıtlı"
        case .unregistered: return "Kayıt dışı"
        case .temporary: return "Süreli / geçici kullanım"
        case .cloned: return "Klon veya eşleştirilmiş"
        case .lostOrStolen: return "Kayıp / çalıntı"
        }
    }
}

/// Checks the buyer has to do by hand on the phone; the cable cannot answer them.
public struct ManualCheck: Identifiable, Equatable, Sendable {
    public enum Answer: String, Sendable { case unanswered, passed, failed }

    public let id: String
    public let title: String
    public let instruction: String
    public let failureSeverity: Severity
}

public enum Inspector {
    // MARK: Cable findings

    public static func findings(for device: DeviceSnapshot, now: Date = Date()) -> [Finding] {
        var result: [Finding] = []
        let model = Catalog.model(for: device.productType)

        result.append(Finding(
            id: "model", group: .identity, title: "Model",
            value: Catalog.modelName(for: device.productType),
            detail: storageText(device.totalDiskBytes).map { "\($0) depolama · iOS \(device.osVersion)" } ?? "iOS \(device.osVersion)",
            severity: .info
        ))
        result.append(originFinding(device))
        if let production = productionFinding(device, model: model) { result.append(production) }

        result.append(regionFinding(device))
        if Catalog.isESIMOnly(productType: device.productType, regionCode: device.regionCode) {
            result.append(Finding(
                id: "esim", group: .network, title: "SIM yuvası", value: "Yok, yalnızca eSIM",
                detail: "ABD modeli. Fiziksel SIM takılamaz; operatörünün eSIM verdiğinden emin ol.",
                severity: .warning
            ))
        }
        result.append(contentsOf: imeiFindings(device))

        result.append(activationFinding(device))
        result.append(findMyFinding(device))

        result.append(contentsOf: batteryFindings(device, model: model, now: now))
        if let firstUse = batteryFirstUseFinding(device, model: model, now: now) { result.append(firstUse) }
        result.append(contentsOf: partFindings(device, model: model, now: now))

        // iPhone 15 and later keep the battery dates out of the cable diagnostics but show them in Settings.
        let hasBatteryDates = result.contains { $0.id == "battery-first-use" || $0.id == "part-Pil" }
        if !hasBatteryDates, (model?.releaseYear ?? 0) >= 2023 {
            let index = result.lastIndex { $0.group == .battery }.map { $0 + 1 } ?? result.endIndex
            result.insert(Finding(
                id: "battery-dates", group: .battery, title: "Pil üretim ve ilk kullanım tarihi", value: "Telefonda yazıyor",
                detail: "Bu model tarihleri kabloya vermiyor. Ayarlar > Pil > Pil Sağlığı'nda \"Üretim Tarihi\" ve \"İlk Kullanım\" satırlarına bak; ilk kullanım cihazın satış tarihinden belirgin yeniyse pil değişmiştir.",
                severity: .info
            ), at: index)
        }
        return result
    }

    /// Estimates when the battery was first used from its lifetime operating-hours counter.
    static func batteryFirstUseFinding(_ device: DeviceSnapshot, model: Catalog.Model?, now: Date) -> Finding? {
        guard let hours = device.battery?.totalOperatingHours, hours > 0 else { return nil }
        let firstUse = now.addingTimeInterval(-Double(hours) * 3600)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "LLLL yyyy"

        let years = Double(hours) / (24 * 365.25)
        var detail = "Pilin toplam çalışma süresinden (\(String(format: "%.1f", years).replacingOccurrences(of: ".", with: ",")) yıl) hesaplandı; cihaz kapalı beklediyse gerçek tarih daha eskidir. iPhone 15 ve sonrasında kesin tarih Ayarlar > Pil > Pil Sağlığı'nda yazar."
        var severity = Severity.info

        // A battery that started life long after the phone was built was most likely fitted later.
        if let model, let built = SerialNumber.productionDate(serial: device.serialNumber, releaseYear: model.releaseYear) {
            let calendar = Calendar(identifier: .iso8601)
            let builtDate = calendar.date(from: DateComponents(weekOfYear: built.week, yearForWeekOfYear: built.year))
            if let builtDate, firstUse.timeIntervalSince(builtDate) > 270 * 86_400 {
                detail = "Cihaz \(built.year) yılının \(built.week). haftasında üretilmiş, pil ise çok sonra kullanılmaya başlamış: pil değişmiş ya da cihaz uzun süre kapalı beklemiş. " + detail
                severity = .warning
            }
        }
        return Finding(id: "battery-first-use", group: .battery, title: "Pil ilk kullanım (yaklaşık)",
                       value: formatter.string(from: firstUse).capitalized(with: formatter.locale),
                       detail: detail, severity: severity)
    }

    /// Dates each part from its own serial and flags parts made after the phone itself.
    static func partFindings(_ device: DeviceSnapshot, model: Catalog.Model?, now: Date) -> [Finding] {
        let currentYear = Calendar.current.component(.year, from: now)
        let built = model.flatMap { SerialNumber.productionDate(serial: device.serialNumber, releaseYear: $0.releaseYear) }

        return device.parts.compactMap { part in
            guard let date = PartSerial.productionDate(serial: part.serial, releaseYear: model?.releaseYear, currentYear: currentYear)
            else {
                // Newer serial formats carry no date. Still list the part so it is clear it was seen.
                // The battery has its own rows, so it is skipped here.
                return part.name == "Pil" ? nil : Finding(
                    id: "part-\(part.name)", group: .parts, title: part.name, value: "Tarih okunamadı",
                    detail: "Bu parçanın seri numarası tarih taşımıyor; değişip değişmediği buradan anlaşılamaz.",
                    severity: .info)
            }
            let value = "\(date.year), \(date.week). hafta"
            let isBattery = part.name == "Pil"
            let group: FindingGroup = isBattery ? .battery : .parts
            let title = isBattery ? "Pil üretim tarihi" : part.name
            // Two weeks of slack: a part can legitimately be made the same week the phone is assembled.
            if let built, date.year * 53 + date.week > built.year * 53 + built.week + 2 {
                return Finding(id: "part-\(part.name)", group: group, title: title, value: value,
                               detail: "Cihazın kendisinden (\(built.year), \(built.week). hafta) sonra üretilmiş: sonradan takılmış.",
                               severity: .warning)
            }
            return Finding(id: "part-\(part.name)", group: group, title: title, value: value,
                           detail: built == nil ? "Cihazın üretim tarihi bilinmediği için karşılaştırılamadı; diğer parçalardan belirgin yeni olan değişmiş olabilir." : "",
                           severity: .info)
        }
    }

    static func originFinding(_ device: DeviceSnapshot) -> Finding {
        let number = device.modelNumber.isEmpty ? "—" : device.modelNumber
        switch Catalog.origin(forModelNumber: device.modelNumber) {
        case .retail:
            return Finding(id: "origin", group: .identity, title: "Cihaz türü", value: "Sıfır satılmış (\(number))",
                           detail: "Normal perakende cihazı.", severity: .ok)
        case .refurbished:
            return Finding(id: "origin", group: .identity, title: "Cihaz türü", value: "Yenilenmiş (\(number))",
                           detail: "Apple tarafından yenilenip satılmış. Sıfır diye satılıyorsa fiyatı sorgula.", severity: .warning)
        case .replacement:
            return Finding(id: "origin", group: .identity, title: "Cihaz türü", value: "Değişim cihazı (\(number))",
                           detail: "Serviste arızalı bir cihazın yerine verilmiş. Kutudaki seri no ile uyuşmaz; faturayı iste.", severity: .warning)
        case .personalized:
            return Finding(id: "origin", group: .identity, title: "Cihaz türü", value: "Kişiselleştirilmiş (\(number))",
                           detail: "Arkasına yazı kazınmış olarak satılmış.", severity: .info)
        case .demo:
            return Finding(id: "origin", group: .identity, title: "Cihaz türü", value: "Mağaza teşhir cihazı (\(number))",
                           detail: "Satış için üretilmemiş teşhir ürünü.", severity: .critical)
        case .unknown:
            return Finding(id: "origin", group: .identity, title: "Cihaz türü", value: number,
                           detail: "Model numarası tanınmadı.", severity: .info)
        }
    }

    static func productionFinding(_ device: DeviceSnapshot, model: Catalog.Model?) -> Finding? {
        guard let model,
              let date = SerialNumber.productionDate(serial: device.serialNumber, releaseYear: model.releaseYear)
        else { return nil }
        return Finding(
            id: "production", group: .identity, title: "Üretim tarihi",
            value: "\(date.year), \(date.week). hafta",
            detail: "Seri numarasından hesaplandı. Garanti ve ilk kullanım tarihi için Apple sorgusunu aç.",
            severity: .info
        )
    }

    static func regionFinding(_ device: DeviceSnapshot) -> Finding {
        let code = device.regionCode
        guard !code.isEmpty else {
            return Finding(id: "region", group: .network, title: "Satış bölgesi", value: "Okunamadı",
                           detail: "Bölge kodu yok; BTK sorgusunu mutlaka yap.", severity: .warning)
        }
        if code == "TU" {
            return Finding(id: "region", group: .network, title: "Satış bölgesi", value: "Türkiye (\(device.regionInfo))",
                           detail: "Türkiye için üretilmiş. IMEI yine de klonlanmış olabilir; BTK sorgusunu atlama.", severity: .ok)
        }
        let name = Catalog.regionName(for: code) ?? "Bilinmeyen bölge"
        var detail = "Yurt dışı cihazı. Pasaportla kaydedilmemişse Türk hattıyla 120 gün sonra kapanır."
        switch code {
        case "J", "KH": detail += " Bu bölgenin cihazlarında kamera deklanşör sesi kapatılamaz."
        case "CH": detail += " Çin modellerinde eSIM yoktur."
        default: break
        }
        return Finding(id: "region", group: .network, title: "Satış bölgesi", value: "\(name) (\(device.regionInfo))",
                       detail: detail, severity: .warning)
    }

    static func imeiFindings(_ device: DeviceSnapshot) -> [Finding] {
        guard !device.imei.isEmpty else {
            return [Finding(id: "imei", group: .network, title: "IMEI", value: "Okunamadı",
                            detail: "Cihaz IMEI vermedi. Şebeke kartı arızalı ya da değiştirilmiş olabilir.", severity: .critical)]
        }
        return [("imei", "IMEI", device.imei), ("imei2", "IMEI 2", device.imei2)]
            .filter { !$0.2.isEmpty }
            .map { id, title, value in
                IMEI.isValid(value)
                    ? Finding(id: id, group: .network, title: title, value: value,
                              detail: "Cihazın içinden okundu; kutudaki ve Ayarlar'daki numarayla karşılaştır.", severity: .info)
                    : Finding(id: id, group: .network, title: title, value: value,
                              detail: "Numara geçerli bir IMEI biçiminde değil.", severity: .critical)
            }
    }

    static func activationFinding(_ device: DeviceSnapshot) -> Finding {
        switch device.activationState {
        case "Activated":
            return Finding(id: "activation", group: .locks, title: "Aktivasyon", value: "Etkin", severity: .ok)
        case "":
            return Finding(id: "activation", group: .locks, title: "Aktivasyon", value: "Okunamadı", severity: .info)
        default:
            return Finding(id: "activation", group: .locks, title: "Aktivasyon", value: "Etkin değil (\(device.activationState))",
                           detail: "Cihaz kurulum ekranında. Sıfırlamadan sonra iCloud kilidi isteyip istemediğini gör.", severity: .warning)
        }
    }

    static func findMyFinding(_ device: DeviceSnapshot) -> Finding {
        switch device.findMyEnabled {
        case true?:
            return Finding(id: "findmy", group: .locks, title: "iPhone'umu Bul", value: "Açık",
                           detail: "Cihaz satıcının Apple hesabına bağlı. Satıcı hesaptan çıkıp cihazı sıfırlamadan ödeme yapma; yoksa cihaz sende kilitlenir.",
                           severity: .critical)
        case false?:
            return Finding(id: "findmy", group: .locks, title: "iPhone'umu Bul", value: "Kapalı",
                           detail: "Aktivasyon kilidi görünmüyor.", severity: .ok)
        case nil:
            return Finding(id: "findmy", group: .locks, title: "iPhone'umu Bul", value: "Okunamadı",
                           detail: "Ayarlar'da en üstteki hesap adından elle kontrol et.", severity: .pending)
        }
    }

    static func batteryFindings(_ device: DeviceSnapshot, model: Catalog.Model?, now: Date) -> [Finding] {
        guard let battery = device.battery else {
            return [Finding(id: "battery", group: .battery, title: "Pil sağlığı", value: "Okunamadı",
                            detail: "Ayarlar > Pil > Pil Sağlığı ekranından bak.", severity: .pending)]
        }
        var result: [Finding] = []
        if let health = battery.healthPercent {
            let severity: Severity = health >= 85 ? .ok : (health >= 80 ? .info : .warning)
            let detail = health < 80 ? "Yüzde 80'in altı: pil değişimi gerekir, pazarlıkta düş." : ""
            result.append(Finding(id: "battery", group: .battery, title: "Pil sağlığı", value: "%\(health)",
                                  detail: detail, severity: severity))
        }
        if let cycles = battery.cycleCount {
            let age = model.map { Calendar.current.component(.year, from: now) - $0.releaseYear } ?? 0
            if age >= 3, cycles < 150 {
                result.append(Finding(id: "cycles", group: .battery, title: "Şarj döngüsü", value: "\(cycles)",
                                      detail: "Bu yaştaki bir cihaz için çok düşük: pil büyük olasılıkla değişmiş. Orijinal olup olmadığını Ayarlar'dan kontrol et.",
                                      severity: .warning))
            } else {
                result.append(Finding(id: "cycles", group: .battery, title: "Şarj döngüsü", value: "\(cycles)",
                                      detail: cycles > 800 ? "Yüksek kullanım; pil ömrünün sonuna yakın." : "",
                                      severity: cycles > 800 ? .warning : .info))
            }
        }
        return result
    }

    static func storageText(_ bytes: Int64?) -> String? {
        guard let bytes, bytes > 0 else { return nil }
        let gigabytes = Double(bytes) / 1_000_000_000
        return gigabytes >= 1000 ? "\(Int((gigabytes / 1000).rounded())) TB" : "\(Int(gigabytes.rounded())) GB"
    }

    // MARK: BTK

    public static func btkFinding(id: String, title: String, status: BTKStatus, regionCode: String) -> Finding {
        let foreign = regionCode != "TU"
        switch status {
        case .notChecked:
            return Finding(id: id, group: .network, title: title, value: "Sorgulanmadı",
                           detail: "En önemli kontrol bu. Numarayı kopyalayıp e-Devlet'te sorgula ve sonucu işaretle.", severity: .pending)
        case .registered:
            return Finding(id: id, group: .network, title: title, value: "Kayıtlı",
                           detail: foreign
                               ? "Yurt dışı cihazı ama kaydı yapılmış. Sorgu sonucundaki kaynağın \"pasaport / bireysel kayıt\" olduğunu gör."
                               : "Türkiye'de kayıtlı; her hatla çalışır.",
                           severity: .ok)
        case .unregistered:
            return Finding(id: id, group: .network, title: title, value: "Kayıt dışı",
                           detail: "Türk hattıyla kısa süre çalışıp kapanır. Kayıt harcını ve pasaport şartını hesaba katmadan alma.", severity: .critical)
        case .temporary:
            return Finding(id: id, group: .network, title: title, value: "Süreli kullanım",
                           detail: "120 günlük süre işliyor; bitince şebekeye kapanır. Kalıcı kayıt yapılmadan alma.", severity: .critical)
        case .cloned:
            return Finding(id: id, group: .network, title: title, value: "Klon / eşleştirilmiş",
                           detail: "Yalnızca eşleştirildiği hatlarla çalışır. Satıcının SIM'iyle çalışması seninkiyle çalışacağını göstermez.", severity: .critical)
        case .lostOrStolen:
            return Finding(id: id, group: .network, title: title, value: "Kayıp / çalıntı",
                           detail: "Şebekeye kapalı ve hukuken sorunlu. Alma.", severity: .critical)
        }
    }

    // MARK: Manual checks

    public static let manualChecks: [ManualCheck] = [
        ManualCheck(id: "own-sim", title: "Kendi SIM'inle arama yaptın",
                    instruction: "Kendi hattını tak, bir numarayı ara ve mobil veriyle bir sayfa aç. Satıcının SIM'i kanıt sayılmaz.",
                    failureSeverity: .critical),
        ManualCheck(id: "carrier-lock", title: "Operatör kilidi yok",
                    instruction: "Ayarlar > Genel > Hakkında > Operatör Kilidi satırında \"SIM kısıtlaması yok\" yazmalı.",
                    failureSeverity: .critical),
        ManualCheck(id: "imei-match", title: "IMEI her yerde aynı",
                    instruction: "Buradaki IMEI, Ayarlar > Genel > Hakkında ve kutu etiketi aynı olmalı.",
                    failureSeverity: .warning),
        ManualCheck(id: "parts", title: "Parça geçmişi temiz",
                    instruction: "Ayarlar > Genel > Hakkında > Parça ve Servis Geçmişi. \"Bilinmeyen parça\" yazan pil, ekran ya da kamera orijinal değildir. Bölüm hiç yoksa kayıtlı değişim yok demektir (iPhone XR/XS ve sonrası).",
                    failureSeverity: .warning),
        ManualCheck(id: "biometrics", title: "Face ID / Touch ID çalışıyor",
                    instruction: "Ayarlar > Face ID ve Parola'dan yeni yüz ya da parmak izi eklemeyi dene. Ekran değişiminde sık bozulur.",
                    failureSeverity: .warning),
        ManualCheck(id: "true-tone", title: "True Tone seçeneği var",
                    instruction: "Denetim Merkezi'nde parlaklığa basılı tut. True Tone yoksa ekran büyük olasılıkla yan sanayi.",
                    failureSeverity: .warning),
    ]

    public static func manualFinding(_ check: ManualCheck, answer: ManualCheck.Answer) -> Finding {
        switch answer {
        case .unanswered:
            return Finding(id: check.id, group: .network, title: check.title, value: "Bakılmadı", severity: .pending)
        case .passed:
            return Finding(id: check.id, group: .network, title: check.title, value: "Tamam", severity: .ok)
        case .failed:
            return Finding(id: check.id, group: .network, title: check.title, value: "Sorunlu", severity: check.failureSeverity)
        }
    }

    // MARK: Verdict

    public struct Verdict: Equatable, Sendable {
        public let severity: Severity
        public let headline: String
        public let summary: String
    }

    public static func verdict(for findings: [Finding]) -> Verdict {
        let critical = findings.filter { $0.severity == .critical }
        let warnings = findings.filter { $0.severity == .warning }
        let pending = findings.filter { $0.severity == .pending }

        if !critical.isEmpty {
            return Verdict(severity: .critical, headline: "Bu haliyle alma",
                           summary: critical.map(\.title).joined(separator: " · "))
        }
        if !pending.isEmpty {
            return Verdict(severity: .pending, headline: "\(pending.count) kontrol eksik",
                           summary: warnings.isEmpty
                               ? "Kablodan okunanlar temiz. Kalan kontrolleri bitirmeden karar verme."
                               : "\(warnings.count) uyarı var. Kalan kontrolleri bitirmeden karar verme.")
        }
        if !warnings.isEmpty {
            return Verdict(severity: .warning, headline: "Alınabilir, \(warnings.count) uyarıyla",
                           summary: warnings.map(\.title).joined(separator: " · "))
        }
        return Verdict(severity: .ok, headline: "Temiz görünüyor", summary: "Tüm kontroller sorunsuz.")
    }

    // MARK: Report

    public static func reportText(device: DeviceSnapshot, findings: [Finding], date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short

        let verdict = verdict(for: findings)
        var lines = [
            "iPhone ön kontrol raporu — \(formatter.string(from: date))",
            "Seri no: \(device.serialNumber)",
            "Sonuç: \(verdict.headline)",
            "",
        ]
        for finding in findings {
            let mark: String
            switch finding.severity {
            case .ok: mark = "✓"
            case .info: mark = "·"
            case .pending: mark = "?"
            case .warning: mark = "!"
            case .critical: mark = "✗"
            }
            lines.append("\(mark) \(finding.title): \(finding.value)")
            if !finding.detail.isEmpty, finding.severity >= .warning { lines.append("    \(finding.detail)") }
        }
        return lines.joined(separator: "\n")
    }
}
