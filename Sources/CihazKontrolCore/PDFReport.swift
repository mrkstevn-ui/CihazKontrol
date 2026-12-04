import CoreGraphics
import CoreText
import Foundation

/// Lays the findings out as a printable A4 report with selectable text.
public enum PDFReport {
    private static let page = CGRect(x: 0, y: 0, width: 595, height: 842)
    private static let margin: CGFloat = 48
    private static var contentWidth: CGFloat { page.width - margin * 2 }

    public static func fileName(device: DeviceSnapshot, date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        // The model string comes from the phone, so keep path separators out of the name.
        let model = Catalog.modelName(for: device.productType).components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-")
        return "Cihaz Kontrol - \(model) - \(formatter.string(from: date)).pdf"
    }

    public static func data(device: DeviceSnapshot, findings: [Finding], date: Date = Date()) -> Data {
        let output = NSMutableData()
        var mediaBox = page
        let info = [kCGPDFContextTitle: "iPhone ön kontrol raporu"] as CFDictionary
        guard let consumer = CGDataConsumer(data: output),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, info) else { return Data() }

        var pageNumber = 0
        var top: CGFloat = 0

        func beginPage() {
            context.beginPDFPage(nil)
            pageNumber += 1
            top = page.height - margin
            let footer = text("Bu rapor bir ön kontroldür; cihazın sorunsuz olduğunu garanti etmez.   ·   Sayfa \(pageNumber)", size: 8, gray: 0.45)
            draw(footer, in: context, top: margin - 12, height: height(of: footer))
        }

        beginPage()
        for block in blocks(device: device, findings: findings, date: date) {
            let blockHeight = height(of: block.text)
            // A block never splits, so a section title stays with its first row.
            if top - block.spacing - blockHeight < margin {
                context.endPDFPage()
                beginPage()
            } else {
                top -= block.spacing
            }
            draw(block.text, in: context, top: top, height: blockHeight)
            top -= blockHeight
        }
        context.endPDFPage()
        context.closePDF()
        return output as Data
    }

    // MARK: Content

    private struct Block {
        let text: NSAttributedString
        let spacing: CGFloat
    }

    private static func blocks(device: DeviceSnapshot, findings: [Finding], date: Date) -> [Block] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateStyle = .long
        formatter.timeStyle = .short

        let verdict = Inspector.verdict(for: findings)
        let serial = device.serialNumber.isEmpty ? "okunamadı" : device.serialNumber

        var result = [
            Block(text: text("iPhone ön kontrol raporu", size: 20, bold: true), spacing: 0),
            Block(text: text("\(Catalog.modelName(for: device.productType))  ·  Seri no: \(serial)\n\(formatter.string(from: date))", size: 10, gray: 0.35), spacing: 6),
            Block(text: text("Sonuç: \(verdict.headline)", size: 15, bold: true), spacing: 18),
            Block(text: text(verdict.summary, size: 10, gray: 0.25), spacing: 4),
        ]

        let manualIDs = Set(Inspector.manualChecks.map(\.id))
        var sections = FindingGroup.allCases.map { group in
            (group.rawValue, findings.filter { $0.group == group && !manualIDs.contains($0.id) })
        }
        sections.append(("Telefonda elle bak", findings.filter { manualIDs.contains($0.id) }))

        for (title, rows) in sections {
            for (index, finding) in rows.enumerated() {
                let block = NSMutableAttributedString()
                if index == 0 { block.append(text("\(title)\n", size: 12, bold: true)) }
                block.append(row(finding))
                result.append(Block(text: block, spacing: index == 0 ? 18 : 7))
            }
        }
        return result
    }

    private static func row(_ finding: Finding) -> NSAttributedString {
        let result = NSMutableAttributedString()
        // The level is written out so it survives black-and-white printing.
        result.append(text("\(label(finding.severity))  ", size: 8, bold: true, gray: finding.severity >= .warning ? 0 : 0.45))
        result.append(text("\(finding.title): ", size: 10))
        result.append(text(finding.value, size: 10, bold: true))
        if !finding.detail.isEmpty { result.append(text("\n\(finding.detail)", size: 9, gray: 0.35)) }
        return result
    }

    private static func label(_ severity: Severity) -> String {
        switch severity {
        case .ok: return "[Sorun yok]"
        case .info: return "[Bilgi]"
        case .pending: return "[Bakılmadı]"
        case .warning: return "[Uyarı]"
        case .critical: return "[Ciddi sorun]"
        }
    }

    // MARK: Drawing

    private static func text(_ string: String, size: CGFloat, bold: Bool = false, gray: CGFloat = 0) -> NSAttributedString {
        // A named font, not the system UI font, so copied and searched text comes out intact.
        let font = CTFontCreateWithName((bold ? "HelveticaNeue-Bold" : "HelveticaNeue") as CFString, size, nil)
        return NSAttributedString(string: string, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: gray, alpha: 1),
        ])
    }

    private static func height(of text: NSAttributedString) -> CGFloat {
        let setter = CTFramesetterCreateWithAttributedString(text)
        let size = CTFramesetterSuggestFrameSizeWithConstraints(
            setter, CFRange(), nil, CGSize(width: contentWidth, height: .greatestFiniteMagnitude), nil)
        return ceil(size.height) + 1
    }

    private static func draw(_ text: NSAttributedString, in context: CGContext, top: CGFloat, height: CGFloat) {
        let setter = CTFramesetterCreateWithAttributedString(text)
        let box = CGRect(x: margin, y: top - height, width: contentWidth, height: height)
        CTFrameDraw(CTFramesetterCreateFrame(setter, CFRange(), CGPath(rect: box, transform: nil), nil), context)
    }
}
