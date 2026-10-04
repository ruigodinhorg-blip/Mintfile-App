//
//  PDFExport.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData
import UIKit
import CoreText

// MARK: - Teilen

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - PDF-Erzeugung

enum DocumentPDFComposer {

    static func makePDF(for documents: [OfficeDocument]) -> URL? {
        guard !documents.isEmpty else { return nil }

        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // A4 (72 dpi)
        let margin: CGFloat = 52
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "d. MMMM yyyy, HH:mm"
        let exportedDate = formatter.string(from: Date())

        let shortFormatter = DateFormatter()
        shortFormatter.locale = Locale(identifier: "de_DE")
        shortFormatter.dateFormat = "d. MMMM yyyy"

        let data = renderer.pdfData { context in
            let cg = context.cgContext
            var pageNumber = 0

            func beginPage() {
                context.beginPage()
                pageNumber += 1

                let footerFont = UIFont.systemFont(ofSize: 8)
                let footerLeft = NSAttributedString(
                    string: "OfficeFlow · Exportiert am \(exportedDate)",
                    attributes: [.font: footerFont, .foregroundColor: UIColor.gray])
                footerLeft.draw(at: CGPoint(x: margin, y: pageRect.height - margin + 18))

                let footerRight = NSAttributedString(
                    string: "Seite \(pageNumber)",
                    attributes: [.font: footerFont, .foregroundColor: UIColor.gray])
                let rightSize = footerRight.size()
                footerRight.draw(at: CGPoint(x: pageRect.width - margin - rightSize.width,
                                             y: pageRect.height - margin + 18))
            }

            func drawWrapped(_ string: String,
                             font: UIFont,
                             color: UIColor,
                             y: CGFloat) -> CGFloat {
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let attributed = NSAttributedString(string: string, attributes: attributes)
                let width = pageRect.width - 2 * margin
                let bounds = attributed.boundingRect(
                    with: CGSize(width: width, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil)
                let height = ceil(bounds.height)
                attributed.draw(
                    with: CGRect(x: margin, y: y, width: width, height: height),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil)
                return height
            }

            for doc in documents {
                beginPage()
                var y = margin

                // Titel
                y += drawWrapped(doc.title,
                                 font: .boldSystemFont(ofSize: 22),
                                 color: .black,
                                 y: y)
                y += 20

                // Metadaten
                let metaFont = UIFont.systemFont(ofSize: 11)
                func meta(_ label: String, _ value: String) {
                    let labelAttr = NSAttributedString(
                        string: "\(label):  ",
                        attributes: [.font: metaFont, .foregroundColor: UIColor.gray])
                    let valueAttr = NSAttributedString(
                        string: value,
                        attributes: [.font: metaFont, .foregroundColor: UIColor.darkGray])
                    labelAttr.draw(at: CGPoint(x: margin, y: y))
                    valueAttr.draw(at: CGPoint(x: margin + labelAttr.size().width, y: y))
                    y += 17
                }

                meta("Kategorie", doc.category.name)
                meta("Status", doc.status.rawValue)
                meta("Erstellt", doc.createdAt.formatted(date: .long, time: .shortened))
                meta("Aktualisiert", doc.updatedAt.formatted(date: .long, time: .shortened))
                if let due = doc.dueDate {
                    meta("Fällig", shortFormatter.string(from: due))
                }
                if !doc.tags.isEmpty {
                    meta("Tags", doc.tags.joined(separator: ", "))
                }

                // Trennlinie
                cg.setStrokeColor(UIColor(white: 0.8, alpha: 1).cgColor)
                cg.setLineWidth(0.8)
                cg.move(to: CGPoint(x: margin, y: y))
                cg.addLine(to: CGPoint(x: pageRect.width - margin, y: y))
                cg.strokePath()
                y += 22

                // Inhalt (mit Seitenumbruch)
                let content = doc.documentContent.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !content.isEmpty else { continue }

                let paragraph = NSMutableParagraphStyle()
                paragraph.lineSpacing = 4
                let body = NSAttributedString(
                    string: content,
                    attributes: [
                        .font: UIFont.systemFont(ofSize: 12),
                        .foregroundColor: UIColor.darkGray,
                        .paragraphStyle: paragraph
                    ])

                let framesetter = CTFramesetterCreateWithAttributedString(body as CFAttributedString)
                var location = 0
                while location < body.length {
                    if location > 0 {
                        beginPage()
                        y = margin
                    }
                    let textRect = CGRect(x: margin,
                                          y: y,
                                          width: pageRect.width - 2 * margin,
                                          height: pageRect.height - margin - y)
                    guard textRect.height > 20 else { break }
                    let path = CGPath(rect: textRect, transform: nil)
                    let frame = CTFramesetterCreateFrame(
                        framesetter,
                        CFRange(location: location, length: 0),
                        path,
                        nil)
                    cg.saveGState()
                    cg.textMatrix = .identity
                    CTFrameDraw(frame, cg)
                    cg.restoreGState()

                    let visible = CTFrameGetVisibleStringRange(frame)
                    if visible.length == 0 { break }
                    location = visible.location + visible.length
                }
            }
        }

        let baseName: String
        if documents.count == 1 {
            baseName = documents[0].title
                .replacingOccurrences(of: "[/\\\\?%*:|\"<>\\n]", with: "-", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            baseName = "OfficeFlow-Export"
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(baseName)-\(Int(Date().timeIntervalSince1970)).pdf")

        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }
}
