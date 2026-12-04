import Foundation

/// What the buyer reads off Settings > Battery > Battery Health and types in.
/// The app compares it with what the cable reported and with the other dates on the phone.
public struct BatteryEntry: Equatable, Sendable {
    public struct MonthYear: Equatable, Sendable {
        public var year: Int
        public var month: Int

        public init(year: Int, month: Int) {
            self.year = year
            self.month = month
        }

        var index: Int { year * 12 + month - 1 }
    }

    public var healthPercent: Int?
    public var cycleCount: Int?

    /// Month and year are picked one at a time; there is no date until both are chosen.
    public struct Draft: Equatable, Sendable {
        public var month: Int?
        public var year: Int?

        public init(_ date: MonthYear? = nil) {
            month = date?.month
            year = date?.year
        }

        var date: MonthYear? {
            guard let month, let year else { return nil }
            return MonthYear(year: year, month: month)
        }
    }

    public var manufacturedDraft = Draft()
    public var firstUsedDraft = Draft()

    public var manufactured: MonthYear? { manufacturedDraft.date }
    public var firstUsed: MonthYear? { firstUsedDraft.date }

    public init(manufactured: MonthYear? = nil, firstUsed: MonthYear? = nil, healthPercent: Int? = nil, cycleCount: Int? = nil) {
        manufacturedDraft = Draft(manufactured)
        firstUsedDraft = Draft(firstUsed)
        self.healthPercent = healthPercent
        self.cycleCount = cycleCount
    }
}

extension Inspector {
    private static let monthNames = ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
                                     "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]

    static func text(_ date: BatteryEntry.MonthYear) -> String {
        "\(monthNames[max(0, min(11, date.month - 1))]) \(date.year)"
    }

    /// Converts a year/week production date to a month index comparable with typed month/year values.
    static func monthIndex(_ date: SerialNumber.ProductionDate) -> Int {
        date.year * 12 + min(11, (date.week - 1) * 12 / 53)
    }

    /// The date the phone was put together: from its serial when that carries one,
    /// otherwise the newest camera module, which cannot be newer than the phone.
    static func assemblyReference(for device: DeviceSnapshot, now: Date) -> (label: String, monthIndex: Int)? {
        let model = Catalog.model(for: device.productType)
        if let model, let built = SerialNumber.productionDate(serial: device.serialNumber, releaseYear: model.releaseYear) {
            return ("cihazın üretimi", monthIndex(built))
        }
        let currentYear = Calendar.current.component(.year, from: now)
        let newest = device.parts
            .filter { $0.name != "Pil" }
            .compactMap { PartSerial.productionDate(serial: $0.serial, releaseYear: model?.releaseYear, currentYear: currentYear) }
            .map(monthIndex)
            .max()
        return newest.map { ("en yeni kamera modülü", $0) }
    }

    public static func batteryEntryFindings(_ entry: BatteryEntry, device: DeviceSnapshot, now: Date = Date()) -> [Finding] {
        var result: [Finding] = []

        if let typed = entry.healthPercent {
            if let read = device.battery?.healthPercent {
                let matches = abs(typed - read) <= 4
                result.append(Finding(
                    id: "entry-health", group: .battery, title: "Pil sağlığı karşılaştırması",
                    value: matches ? "Uyuşuyor" : "Uyuşmuyor",
                    detail: matches
                        ? "Ayarlar %\(typed), kablo %\(read)."
                        : "Ayarlar %\(typed) gösteriyor, kablodan %\(read) okundu. Bu kadar fark, pil bilgisinin değiştirildiğine ya da orijinal olmayan pile işaret eder.",
                    severity: matches ? .ok : .warning
                ))
            }
        }

        if let typed = entry.cycleCount, let read = device.battery?.cycleCount {
            let matches = abs(typed - read) <= 3
            result.append(Finding(
                id: "entry-cycles", group: .battery, title: "Döngü sayısı karşılaştırması",
                value: matches ? "Uyuşuyor" : "Uyuşmuyor",
                detail: matches ? "Ayarlar \(typed), kablo \(read)." : "Ayarlar \(typed) gösteriyor, kablodan \(read) okundu.",
                severity: matches ? .ok : .warning
            ))
        }

        if let dates = batteryDatesFinding(entry, device: device, now: now) { result.append(dates) }
        return result
    }

    static func batteryDatesFinding(_ entry: BatteryEntry, device: DeviceSnapshot, now: Date) -> Finding? {
        guard entry.manufactured != nil || entry.firstUsed != nil else { return nil }
        var problems: [String] = []
        let reference = assemblyReference(for: device, now: now)

        if let made = entry.manufactured, let used = entry.firstUsed {
            let gap = used.index - made.index
            if gap < 0 {
                problems.append("İlk kullanım üretimden önce görünüyor; tarihleri yanlış girmiş olabilirsin.")
            } else if gap > 9 {
                problems.append("Pil üretildikten \(gap) ay sonra kullanılmaya başlamış; fabrikada takılan pil bu kadar beklemez.")
            }
        }
        if let made = entry.manufactured, let reference, made.index - reference.monthIndex > 4 {
            problems.append("Pil, \(reference.label) tarihinden \(made.index - reference.monthIndex) ay sonra üretilmiş: sonradan takılmış.")
        }
        if let used = entry.firstUsed, let reference, used.index - reference.monthIndex > 12 {
            problems.append("İlk kullanım, \(reference.label) tarihinden \(used.index - reference.monthIndex) ay sonra: pil değişmiş ya da cihaz çok uzun süre satılmadan beklemiş.")
        }

        let summary = [entry.manufactured.map { "üretim \(text($0))" }, entry.firstUsed.map { "ilk kullanım \(text($0))" }]
            .compactMap { $0 }.joined(separator: ", ")
        if problems.isEmpty {
            return Finding(
                id: "entry-dates", group: .battery, title: "Pil tarihleri", value: "Tutarlı",
                detail: reference == nil
                    ? "Girilen: \(summary). Cihazda karşılaştıracak başka tarih okunamadı; yalnızca iki tarih birbiriyle karşılaştırıldı."
                    : "Girilen: \(summary). Cihazın diğer tarihleriyle uyumlu.",
                severity: .ok
            )
        }
        return Finding(id: "entry-dates", group: .battery, title: "Pil tarihleri", value: "Uyuşmazlık var",
                       detail: problems.joined(separator: " "), severity: .warning)
    }
}
