//
//  LetterPDF.swift
//  OfficeFlow
//

import UIKit
import CoreText
import SwiftData

// MARK: - DIN-A4-Brief als PDF

enum LetterPDFComposer {

    /// Erzeugt einen Brief im DIN-A4-Format (595,28 × 841,89 pt) nach DIN 5008.
    /// Optional wird im Anschriftenfeld oben rechts ein Porto-Feld aufgedruckt –
    /// exakt in der Frankierzone der Deutschen Post (rechtsbündig am rechten
    /// Rand, Oberkante 45 mm von der Oberkante des Blattes) –, auf das die
    /// Briefmarke bzw. die über e-Porto gekaufte Internetmarke kommt.
    static func makePDF(senderName: String,
                        senderAddress: String,
                        recipientAddress: String,
                        subject: String,
                        body: String,
                        postage: PostageFormat?,
                        letterDate: Date = Date()) -> URL? {

        let pageRect = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
        let leftMargin: CGFloat = 85       // Adressanfang laut DIN 5008
        let rightMargin: CGFloat = 56.7    // 20 mm
        let topMargin: CGFloat = 56.7      // 20 mm
        let bottomMargin: CGFloat = 56.7
        let textWidth = pageRect.width - leftMargin - rightMargin

        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "de_DE")
        dateFormatter.dateFormat = "d. MMMM yyyy"
        let dateString = dateFormatter.string(from: letterDate)

        let firstAddressLine = senderAddress
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first.map(String.init) ?? ""
        let trimmedName = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let senderLine = [trimmedName, firstAddressLine]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")

        let data = renderer.pdfData { context in
            let cg = context.cgContext
            var pageNumber = 0

            func beginPage() {
                context.beginPage()
                pageNumber += 1

                let footerFont = UIFont.systemFont(ofSize: 8)
                let footerLeft = NSAttributedString(
                    string: "OfficeFlow · Brief",
                    attributes: [.font: footerFont, .foregroundColor: UIColor.gray])
                footerLeft.draw(at: CGPoint(x: leftMargin, y: pageRect.height - 40))

                let footerRight = NSAttributedString(
                    string: "Seite \(pageNumber)",
                    attributes: [.font: footerFont, .foregroundColor: UIColor.gray])
                let size = footerRight.size()
                footerRight.draw(at: CGPoint(x: pageRect.width - rightMargin - size.width,
                                             y: pageRect.height - 40))
            }

            // Porto-Feld in der Frankierzone der Deutschen Post: im
            // Anschriftenfeld oben rechts, rechtsbündig am rechten Rand,
            // Oberkante 45 mm von der Blattoberkante (74 × 30 mm).
            func drawPostageBox() {
                guard let postage else { return }
                let mm: CGFloat = 2.8346  // Punkt pro Millimeter
                let boxWidth: CGFloat = 74 * mm
                let boxHeight: CGFloat = 30 * mm
                let boxRect = CGRect(x: pageRect.width - rightMargin - boxWidth,
                                     y: 45 * mm,
                                     width: boxWidth,
                                     height: boxHeight)

                cg.saveGState()
                cg.setStrokeColor(UIColor(white: 0.35, alpha: 1).cgColor)
                cg.setLineWidth(1.2)
                cg.setLineDash(phase: 0, lengths: [4, 3])
                let path = UIBezierPath(roundedRect: boxRect, cornerRadius: 6)
                cg.addPath(path.cgPath)
                cg.strokePath()
                cg.restoreGState()

                let title = NSAttributedString(
                    string: "Porto",
                    attributes: [.font: UIFont.boldSystemFont(ofSize: 9),
                                 .foregroundColor: UIColor.gray])
                title.draw(at: CGPoint(x: boxRect.midX - title.size().width / 2,
                                       y: boxRect.minY + 8))

                let format = NSAttributedString(
                    string: postage.rawValue,
                    attributes: [.font: UIFont.systemFont(ofSize: 9),
                                 .foregroundColor: UIColor.gray])
                format.draw(at: CGPoint(x: boxRect.midX - format.size().width / 2,
                                        y: boxRect.minY + 24))

                // Neue Norm: Nur Briefmarken mit Wertangabe sind gültig –
                // daher steht der Frankierwert in Euro deutlich im Feld.
                let price = NSAttributedString(
                    string: postage.price,
                    attributes: [.font: UIFont.boldSystemFont(ofSize: 17),
                                 .foregroundColor: UIColor.black])
                price.draw(at: CGPoint(x: boxRect.midX - price.size().width / 2,
                                       y: boxRect.minY + 44))

                let hint = NSAttributedString(
                    string: "Marke mit Wertangabe aufdrucken",
                    attributes: [.font: UIFont.systemFont(ofSize: 6.5),
                                 .foregroundColor: UIColor(white: 0.55, alpha: 1)])
                hint.draw(at: CGPoint(x: boxRect.midX - hint.size().width / 2,
                                      y: boxRect.minY + 70))

                // Direkte Verbindung zum e-Porto der Deutschen Post: Die
                // Internetmarke lässt sich dort kaufen und hier aufdrucken.
                let ePorto = NSAttributedString(
                    string: "Internetmarke: eporto.de",
                    attributes: [.font: UIFont.systemFont(ofSize: 6.5),
                                 .foregroundColor: UIColor(white: 0.55, alpha: 1)])
                ePorto.draw(at: CGPoint(x: boxRect.midX - ePorto.size().width / 2,
                                        y: boxRect.minY + 80))
            }

            func drawWrapped(_ string: String,
                             font: UIFont,
                             color: UIColor,
                             x: CGFloat,
                             y: CGFloat,
                             width: CGFloat,
                             alignment: NSTextAlignment = .left) -> CGFloat {
                guard !string.isEmpty else { return 0 }
                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = alignment
                let attributed = NSAttributedString(
                    string: string,
                    attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
                let bounds = attributed.boundingRect(
                    with: CGSize(width: width, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil)
                let height = ceil(bounds.height)
                attributed.draw(with: CGRect(x: x, y: y, width: width, height: height),
                                options: [.usesLineFragmentOrigin, .usesFontLeading],
                                context: nil)
                return height
            }

            beginPage()

            // 1. Porto-Feld oben rechts
            drawPostageBox()

            // 2. Absenderzeile (klein, über der Empfängeranschrift)
            var y = topMargin + 46
            if !senderLine.isEmpty {
                y += drawWrapped(senderLine,
                                 font: .systemFont(ofSize: 8),
                                 color: .gray,
                                 x: leftMargin - 16,
                                 y: y,
                                 width: textWidth - 100)
            }
            y += 10

            // 3. Empfängeranschrift (bis zu 6 Zeilen); mit Porto-Feld bleibt
            // die Anschrift links vom Frankierfeld – so wie es die Deutsche
            // Post im Adressfeld vorsieht.
            let addressWidth = postage != nil
                ? textWidth - 74 * 2.8346 - 10
                : textWidth
            let recipientLines = recipientAddress
                .split(separator: "\n", omittingEmptySubsequences: true)
                .prefix(6)
            for line in recipientLines {
                _ = drawWrapped(String(line),
                                font: .systemFont(ofSize: 11.5),
                                color: .black,
                                x: leftMargin,
                                y: y,
                                width: addressWidth)
                y += 16
            }

            // 4. Datum rechtsbündig
            let dateFont = UIFont.systemFont(ofSize: 11)
            let dateAttr = NSAttributedString(string: dateString,
                                              attributes: [.font: dateFont, .foregroundColor: UIColor.black])
            dateAttr.draw(at: CGPoint(x: pageRect.width - rightMargin - dateAttr.size().width,
                                      y: max(y + 14, 252)))

            // 5. Betreff
            let subjectY: CGFloat = 280
            y = subjectY + drawWrapped(subject.trimmingCharacters(in: .whitespacesAndNewlines),
                                       font: .boldSystemFont(ofSize: 12.5),
                                       color: .black,
                                       x: leftMargin,
                                       y: subjectY,
                                       width: textWidth)
            y += 26

            // 6. Brieftext (mit Seitenumbruch)
            let content = body.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !content.isEmpty else { return }

            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = 4
            let bodyText = NSAttributedString(
                string: content,
                attributes: [
                    .font: UIFont.systemFont(ofSize: 11.5),
                    .foregroundColor: UIColor.black,
                    .paragraphStyle: paragraph
                ])

            let framesetter = CTFramesetterCreateWithAttributedString(bodyText as CFAttributedString)
            var location = 0
            var isFirstBodyPage = true
            while location < bodyText.length {
                if !isFirstBodyPage {
                    beginPage()
                    y = topMargin + 40
                }
                let textRect = CGRect(x: leftMargin,
                                      y: y,
                                      width: textWidth,
                                      height: pageRect.height - bottomMargin - 20 - y)
                guard textRect.height > 20 else { break }
                let frame = CTFramesetterCreateFrame(
                    framesetter,
                    CFRange(location: location, length: 0),
                    CGPath(rect: textRect, transform: nil),
                    nil)
                cg.saveGState()
                cg.textMatrix = .identity
                CTFrameDraw(frame, cg)
                cg.restoreGState()

                let visible = CTFrameGetVisibleStringRange(frame)
                if visible.length == 0 { break }
                location = visible.location + visible.length
                isFirstBodyPage = false
            }
        }

        let baseName = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeName = baseName.isEmpty ? "Brief" : baseName
        let cleaned = safeName
            .replacingOccurrences(of: "[/\\\\?%*:|\"<>\\n]", with: "-", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(cleaned)-\(Int(Date().timeIntervalSince1970)).pdf")

        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }

    /// Druckt das PDF über das System-Druckmenü (AirPrint).
    @MainActor
    static func printPDF(at url: URL, jobName: String) {
        let printInfo = UIPrintInfo()
        printInfo.outputType = .general
        printInfo.jobName = jobName

        let controller = UIPrintInteractionController.shared
        controller.printInfo = printInfo
        controller.printingItem = url
        controller.present(animated: true)
    }
}
