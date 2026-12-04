import Foundation

/// Static lookups: model names, sales regions and what the model-number prefix means.
public enum Catalog {
    public struct Model: Equatable, Sendable {
        public let name: String
        public let releaseYear: Int
    }

    static let models: [String: Model] = [
        "iPhone8,1": Model(name: "iPhone 6s", releaseYear: 2015),
        "iPhone8,2": Model(name: "iPhone 6s Plus", releaseYear: 2015),
        "iPhone8,4": Model(name: "iPhone SE (1. nesil)", releaseYear: 2016),
        "iPhone9,1": Model(name: "iPhone 7", releaseYear: 2016),
        "iPhone9,3": Model(name: "iPhone 7", releaseYear: 2016),
        "iPhone9,2": Model(name: "iPhone 7 Plus", releaseYear: 2016),
        "iPhone9,4": Model(name: "iPhone 7 Plus", releaseYear: 2016),
        "iPhone10,1": Model(name: "iPhone 8", releaseYear: 2017),
        "iPhone10,4": Model(name: "iPhone 8", releaseYear: 2017),
        "iPhone10,2": Model(name: "iPhone 8 Plus", releaseYear: 2017),
        "iPhone10,5": Model(name: "iPhone 8 Plus", releaseYear: 2017),
        "iPhone10,3": Model(name: "iPhone X", releaseYear: 2017),
        "iPhone10,6": Model(name: "iPhone X", releaseYear: 2017),
        "iPhone11,2": Model(name: "iPhone XS", releaseYear: 2018),
        "iPhone11,4": Model(name: "iPhone XS Max", releaseYear: 2018),
        "iPhone11,6": Model(name: "iPhone XS Max", releaseYear: 2018),
        "iPhone11,8": Model(name: "iPhone XR", releaseYear: 2018),
        "iPhone12,1": Model(name: "iPhone 11", releaseYear: 2019),
        "iPhone12,3": Model(name: "iPhone 11 Pro", releaseYear: 2019),
        "iPhone12,5": Model(name: "iPhone 11 Pro Max", releaseYear: 2019),
        "iPhone12,8": Model(name: "iPhone SE (2. nesil)", releaseYear: 2020),
        "iPhone13,1": Model(name: "iPhone 12 mini", releaseYear: 2020),
        "iPhone13,2": Model(name: "iPhone 12", releaseYear: 2020),
        "iPhone13,3": Model(name: "iPhone 12 Pro", releaseYear: 2020),
        "iPhone13,4": Model(name: "iPhone 12 Pro Max", releaseYear: 2020),
        "iPhone14,4": Model(name: "iPhone 13 mini", releaseYear: 2021),
        "iPhone14,5": Model(name: "iPhone 13", releaseYear: 2021),
        "iPhone14,2": Model(name: "iPhone 13 Pro", releaseYear: 2021),
        "iPhone14,3": Model(name: "iPhone 13 Pro Max", releaseYear: 2021),
        "iPhone14,6": Model(name: "iPhone SE (3. nesil)", releaseYear: 2022),
        "iPhone14,7": Model(name: "iPhone 14", releaseYear: 2022),
        "iPhone14,8": Model(name: "iPhone 14 Plus", releaseYear: 2022),
        "iPhone15,2": Model(name: "iPhone 14 Pro", releaseYear: 2022),
        "iPhone15,3": Model(name: "iPhone 14 Pro Max", releaseYear: 2022),
        "iPhone15,4": Model(name: "iPhone 15", releaseYear: 2023),
        "iPhone15,5": Model(name: "iPhone 15 Plus", releaseYear: 2023),
        "iPhone16,1": Model(name: "iPhone 15 Pro", releaseYear: 2023),
        "iPhone16,2": Model(name: "iPhone 15 Pro Max", releaseYear: 2023),
        "iPhone17,3": Model(name: "iPhone 16", releaseYear: 2024),
        "iPhone17,4": Model(name: "iPhone 16 Plus", releaseYear: 2024),
        "iPhone17,1": Model(name: "iPhone 16 Pro", releaseYear: 2024),
        "iPhone17,2": Model(name: "iPhone 16 Pro Max", releaseYear: 2024),
        "iPhone17,5": Model(name: "iPhone 16e", releaseYear: 2025),
        "iPhone18,1": Model(name: "iPhone 17 Pro", releaseYear: 2025),
        "iPhone18,2": Model(name: "iPhone 17 Pro Max", releaseYear: 2025),
        "iPhone18,3": Model(name: "iPhone 17", releaseYear: 2025),
        "iPhone18,4": Model(name: "iPhone Air", releaseYear: 2025),
        "iPhone18,5": Model(name: "iPhone 17e", releaseYear: 2026),
        "iPhone19,2": Model(name: "iPhone 18 Pro", releaseYear: 2026),
        "iPhone19,3": Model(name: "iPhone 18 Pro Max", releaseYear: 2026),
        "iPhone19,7": Model(name: "iPhone 18 Pro Max", releaseYear: 2026),
        "iPhone19,4": Model(name: "iPhone Duo", releaseYear: 2026),
    ]

    public static func model(for productType: String) -> Model? { models[productType] }

    /// Display name, falling back to the raw identifier for models newer than the table.
    public static func modelName(for productType: String) -> String {
        models[productType]?.name ?? (productType.isEmpty ? "Bilinmeyen model" : productType)
    }

    static let regions: [String: String] = [
        "TU": "Türkiye",
        "LL": "ABD", "VC": "Kanada", "CL": "Kanada", "E": "Meksika", "BZ": "Brezilya",
        "B": "Birleşik Krallık / İrlanda", "ZD": "Avrupa (Almanya, Hollanda, Belçika, Avusturya…)",
        "D": "Almanya", "FD": "Avusturya / İsviçre", "FB": "Fransa", "NF": "Fransa / Belçika",
        "F": "Fransa", "T": "İtalya", "QL": "İtalya / İspanya / Portekiz", "Y": "İspanya",
        "PO": "Portekiz", "QN": "İskandinavya", "KN": "Danimarka / Norveç", "KS": "Finlandiya / İsveç",
        "PL": "Polonya", "PM": "Polonya", "CZ": "Çekya", "SL": "Slovakya", "MG": "Macaristan",
        "RO": "Romanya", "GR": "Yunanistan", "BG": "Bulgaristan", "CR": "Hırvatistan",
        "RU": "Rusya", "RS": "Rusya","UA": "Ukrayna",
        "AE": "Birleşik Arap Emirlikleri", "AB": "Körfez / Mısır", "AH": "Körfez (Bahreyn, Kuveyt…)",
        "HB": "İsrail",
        "J": "Japonya", "KH": "Güney Kore", "CH": "Çin", "ZP": "Hong Kong / Makao", "TA": "Tayvan",
        "ZA": "Singapur", "MY": "Malezya", "TH": "Tayland", "VN": "Vietnam", "ID": "Endonezya",
        "PA": "Endonezya", "PP": "Filipinler", "HN": "Hindistan", "X": "Avustralya / Yeni Zelanda",
    ]

    public static func regionName(for code: String) -> String? { regions[code] }

    public enum ModelOrigin: Equatable, Sendable {
        case retail, refurbished, replacement, personalized, demo, unknown
    }

    /// First character of the model number says how the unit left Apple.
    public static func origin(forModelNumber modelNumber: String) -> ModelOrigin {
        switch modelNumber.first {
        case "M": return .retail
        case "F": return .refurbished
        case "N": return .replacement
        case "P": return .personalized
        case "3": return .demo
        default: return .unknown
        }
    }

    /// US models from the iPhone 14 onwards ship without a physical SIM tray; iPhone Air has none anywhere.
    public static func isESIMOnly(productType: String, regionCode: String) -> Bool {
        if productType == "iPhone18,4" { return true }
        guard regionCode == "LL", let major = majorVersion(of: productType) else { return false }
        if major >= 15 { return true }
        return productType == "iPhone14,7" || productType == "iPhone14,8"
    }

    static func majorVersion(of productType: String) -> Int? {
        guard productType.hasPrefix("iPhone") else { return nil }
        return Int(productType.dropFirst("iPhone".count).split(separator: ",").first ?? "")
    }
}

public enum IMEI {
    /// Luhn check used by every IMEI; catches typos and badly rewritten numbers.
    public static func isValid(_ imei: String) -> Bool {
        let digits = imei.compactMap(\.wholeNumberValue)
        guard digits.count == 15, digits.count == imei.count else { return false }
        let sum = digits.reversed().enumerated().reduce(0) { total, item in
            guard item.offset % 2 == 1 else { return total + item.element }
            let doubled = item.element * 2
            return total + (doubled > 9 ? doubled - 9 : doubled)
        }
        return sum % 10 == 0
    }
}

public enum SerialNumber {
    public struct ProductionDate: Equatable, Sendable {
        public let year: Int
        public let week: Int
    }

    private static let halfYearCodes = Array("CDFGHJKLMNPQRSTVWXYZ")
    private static let weekCodes = Array("123456789CDFGHJKLMNPQRTVWXY")

    /// Decodes the production week from the old 12-character serial format (used until 2021).
    /// Newer, randomized serials carry no date and return nil.
    public static func productionDate(serial: String, releaseYear: Int) -> ProductionDate? {
        let characters = Array(serial.uppercased())
        guard characters.count == 12,
              let halfIndex = halfYearCodes.firstIndex(of: characters[3]),
              let weekIndex = weekCodes.firstIndex(of: characters[4]) else { return nil }

        // The code repeats every ten years; the release year picks the right decade.
        var year = 2010 + halfIndex / 2
        while year < releaseYear - 1 { year += 10 }
        let week = weekIndex + 1 + (halfIndex % 2 == 1 ? 26 : 0)
        guard year <= releaseYear + 8, week <= 53 else { return nil }
        return ProductionDate(year: year, week: week)
    }
}

public enum PartSerial {
    /// Apple part serials carry a date code after the three-character vendor prefix:
    /// one digit for the year, two for the week, one for the weekday.
    public static func productionDate(serial: String, releaseYear: Int?, currentYear: Int) -> SerialNumber.ProductionDate? {
        let code = Array(serial).dropFirst(3).prefix(4).compactMap(\.wholeNumberValue)
        guard code.count == 4 else { return nil }
        let week = code[1] * 10 + code[2]
        guard (1...53).contains(week), (1...7).contains(code[3]) else { return nil }

        // Only the last digit of the year is stored; take the most recent year that fits the model.
        var year = currentYear - currentYear % 10 + code[0]
        if year > currentYear { year -= 10 }
        if let releaseYear, year < releaseYear - 2 { return nil }
        return .init(year: year, week: week)
    }
}
