//
//  PDFExport.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData
import UIKit
import CoreText
import PDFKit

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

// MARK: - Drucken

enum DocumentPrinter {

    /// Öffnet den iOS-Druckdialog (AirPrint) für eine erzeugte PDF-Datei.
    @MainActor
    static func present(url: URL, jobName: String) {
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = jobName
        controller.printInfo = info
        controller.printingItems = [url]
        _ = controller.present(animated: true)
    }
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
                // Notiz-Historie: Kommentare chronologisch (älteste zuerst)
                // unter dem Inhalt.
                let comments = doc.commentList.reversed()

                guard !content.isEmpty || !comments.isEmpty else { continue }

                if !content.isEmpty {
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

                // Kommentare unter dem Inhalt: Überschrift, Trennlinie und
                // pro Kommentar Datum und Text. Ohne Kommentare bleibt der
                // Export unverändert.
                if !comments.isEmpty {
                    y += 18
                    if y > pageRect.height - margin - 70 {
                        beginPage()
                        y = margin
                    }

                    y += drawWrapped("Kommentare",
                                     font: .boldSystemFont(ofSize: 14),
                                     color: .black,
                                     y: y)
                    y += 6

                    cg.setStrokeColor(UIColor(white: 0.8, alpha: 1).cgColor)
                    cg.setLineWidth(0.8)
                    cg.move(to: CGPoint(x: margin, y: y))
                    cg.addLine(to: CGPoint(x: pageRect.width - margin, y: y))
                    cg.strokePath()
                    y += 14

                    let dateFont = UIFont.systemFont(ofSize: 9)
                    let textFont = UIFont.systemFont(ofSize: 11)

                    for comment in comments {
                        let text = comment.text.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { continue }

                        // Platzbedarf für Datum + Text berechnen; passt er
                        // nicht mehr auf die Seite, beginnt eine neue Seite.
                        let commentAttr = NSAttributedString(
                            string: text,
                            attributes: [.font: textFont, .foregroundColor: UIColor.darkGray])
                        let commentBounds = commentAttr.boundingRect(
                            with: CGSize(width: pageRect.width - 2 * margin,
                                         height: .greatestFiniteMagnitude),
                            options: [.usesLineFragmentOrigin, .usesFontLeading],
                            context: nil)
                        let needed = 14 + ceil(commentBounds.height) + 12

                        if y + needed > pageRect.height - margin {
                            beginPage()
                            y = margin
                        }

                        let dateAttr = NSAttributedString(
                            string: comment.createdAt.formatted(date: .long, time: .shortened),
                            attributes: [.font: dateFont, .foregroundColor: UIColor.gray])
                        dateAttr.draw(at: CGPoint(x: margin, y: y))
                        y += 14

                        y += drawWrapped(text,
                                         font: textFont,
                                         color: .darkGray,
                                         y: y)
                        y += 12
                    }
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

// MARK: - Auswertungsbericht

enum StatisticsPDFComposer {

    /// Erzeugt ein A4-PDF mit einer Zusammenfassung der Kennzahlen:
    /// Gesamtanzahl, Dokumente pro Kategorie, Statusverteilung und
    /// Dokumente pro Monat (letzte 6 Monate).
    static func makeReportPDF(for documents: [OfficeDocument]) -> URL? {
        guard !documents.isEmpty else { return nil }

        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // A4 (72 dpi)
        let margin: CGFloat = 52
        let contentWidth = pageRect.width - 2 * margin
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "d. MMMM yyyy, HH:mm"
        let exportedDate = formatter.string(from: Date())

        let data = renderer.pdfData { context in
            let cg = context.cgContext
            context.beginPage()

            func drawWrapped(_ string: String,
                             font: UIFont,
                             color: UIColor,
                             y: CGFloat) -> CGFloat {
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let attributed = NSAttributedString(string: string, attributes: attributes)
                let bounds = attributed.boundingRect(
                    with: CGSize(width: contentWidth, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil)
                let height = ceil(bounds.height)
                attributed.draw(
                    with: CGRect(x: margin, y: y, width: contentWidth, height: height),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil)
                return height
            }

            // Fußzeile
            let footerFont = UIFont.systemFont(ofSize: 8)
            NSAttributedString(string: "Mintfile · Auswertungsbericht, \(exportedDate)",
                               attributes: [.font: footerFont, .foregroundColor: UIColor.gray])
                .draw(at: CGPoint(x: margin, y: pageRect.height - margin + 18))

            var y = margin

            // Titel
            y += drawWrapped("Auswertungsbericht",
                             font: .boldSystemFont(ofSize: 22),
                             color: .black,
                             y: y)
            y += drawWrapped("Deine Dokumente im Überblick · \(exportedDate)",
                             font: .systemFont(ofSize: 10),
                             color: .gray,
                             y: y + 4)
            y += 18

            // Kennzahlen-Zeile
            let inProgress = documents.filter { $0.status == .inBearbeitung }.count
            let today = Calendar.current.startOfDay(for: Date())
            let dueCount = documents.filter { doc in
                guard let due = doc.dueDate else { return false }
                return due >= today && doc.status != .archiviert && doc.status != .genehmigt
            }.count
            let keyFont = UIFont.boldSystemFont(ofSize: 12)
            let keyText = NSAttributedString(
                string: "Gesamtanzahl: \(documents.count)   ·   In Bearbeitung: \(inProgress)   ·   Fällig: \(dueCount)",
                attributes: [.font: keyFont, .foregroundColor: UIColor.darkGray])
            keyText.draw(at: CGPoint(x: margin, y: y))
            y += 30

            func sectionTitle(_ title: String) {
                y += 14
                y += drawWrapped(title,
                                 font: .boldSystemFont(ofSize: 14),
                                 color: .black,
                                 y: y)
                y += 12
            }

            func separator() {
                cg.setStrokeColor(UIColor(white: 0.8, alpha: 1).cgColor)
                cg.setLineWidth(0.8)
                cg.move(to: CGPoint(x: margin, y: y))
                cg.addLine(to: CGPoint(x: pageRect.width - margin, y: y))
                cg.strokePath()
                y += 10
            }

            // Dokumente pro Kategorie
            var categoryGroups: [(name: String, color: UIColor, count: Int)] = []
            for doc in documents {
                if let index = categoryGroups.firstIndex(where: { $0.name == doc.category.name }) {
                    categoryGroups[index].count += 1
                } else {
                    categoryGroups.append((doc.category.name, UIColor(doc.category.color), 1))
                }
            }
            categoryGroups.sort { $0.count > $1.count }
            let maxCategoryCount = max(categoryGroups.first?.count ?? 1, 1)

            sectionTitle("Dokumente pro Kategorie")
            let barHeight: CGFloat = 12
            let rowGap: CGFloat = 10
            for group in categoryGroups {
                let labelFont = UIFont.systemFont(ofSize: 10)
                let label = NSAttributedString(string: group.name,
                                               attributes: [.font: labelFont, .foregroundColor: UIColor.darkGray])
                label.draw(at: CGPoint(x: margin, y: y))
                y += 14

                let trackRect = CGRect(x: margin, y: y, width: contentWidth, height: barHeight)
                cg.setFillColor(UIColor(white: 0.92, alpha: 1).cgColor)
                cg.fill(trackRect)
                let filled = max(6, trackRect.width * CGFloat(group.count) / CGFloat(maxCategoryCount))
                cg.setFillColor(group.color.cgColor)
                cg.fill(CGRect(x: margin, y: y, width: filled, height: barHeight))

                let countText = NSAttributedString(
                    string: " \(group.count)",
                    attributes: [.font: UIFont.boldSystemFont(ofSize: 10), .foregroundColor: UIColor.darkGray])
                countText.draw(at: CGPoint(x: trackRect.maxX + 4, y: y))
                y += barHeight + rowGap
            }

            separator()

            // Statusverteilung
            sectionTitle("Statusverteilung")
            let dotRadius: CGFloat = 4
            for status in DocStatus.allCases {
                let count = documents.filter { $0.status == status }.count
                let dotCenter = CGPoint(x: margin + dotRadius, y: y + 7)
                cg.setFillColor(UIColor(status.color).cgColor)
                cg.fillEllipse(in: CGRect(x: dotCenter.x - dotRadius,
                                          y: dotCenter.y - dotRadius,
                                          width: dotRadius * 2,
                                          height: dotRadius * 2))
                let rowText = NSAttributedString(
                    string: "  \(status.rawValue) – \(count) Dokumente",
                    attributes: [.font: UIFont.systemFont(ofSize: 11), .foregroundColor: UIColor.darkGray])
                rowText.draw(at: CGPoint(x: margin + dotRadius * 2 + 4, y: y))
                y += 18
            }

            separator()

            // Dokumente pro Monat (letzte 6 Monate)
            sectionTitle("Dokumente pro Monat")
            let cal = Calendar.current
            let monthFormatter = DateFormatter()
            monthFormatter.locale = Locale(identifier: "de_DE")
            monthFormatter.dateFormat = "MMM"

            let months: [(label: String, count: Int, date: Date)] = (0..<6).reversed().map { offset in
                let date = cal.date(byAdding: .month, value: -offset, to: Date()) ?? Date()
                let count = documents.filter { cal.isDate($0.createdAt, equalTo: date, toGranularity: .month) }.count
                return (monthFormatter.string(from: date), count, date)
            }
            let maxMonthCount = max(months.map(\.count).max() ?? 1, 1)
            let chartHeight: CGFloat = 110
            let chartTop = y
            let slotWidth = contentWidth / CGFloat(months.count)
            let barWidth = slotWidth * 0.55

            for (index, month) in months.enumerated() {
                let barHeight = max(2, chartHeight * CGFloat(month.count) / CGFloat(maxMonthCount))
                let barX = margin + slotWidth * CGFloat(index) + (slotWidth - barWidth) / 2
                cg.setFillColor(UIColor(Color.accentColor).cgColor)
                cg.fill(CGRect(x: barX, y: chartTop + chartHeight - barHeight, width: barWidth, height: barHeight))

                let countText = NSAttributedString(
                    string: "\(month.count)",
                    attributes: [.font: UIFont.boldSystemFont(ofSize: 9), .foregroundColor: UIColor.darkGray])
                let countSize = countText.size()
                countText.draw(at: CGPoint(x: barX + (barWidth - countSize.width) / 2,
                                           y: chartTop + chartHeight - barHeight - countSize.height - 2))

                let labelText = NSAttributedString(
                    string: month.label,
                    attributes: [.font: UIFont.systemFont(ofSize: 9), .foregroundColor: UIColor.gray])
                let labelSize = labelText.size()
                labelText.draw(at: CGPoint(x: barX + (barWidth - labelSize.width) / 2,
                                           y: chartTop + chartHeight + 4))
            }
            y = chartTop + chartHeight + 22
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Auswertungsbericht-\(Int(Date().timeIntervalSince1970)).pdf")
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }
}

// MARK: - Anhänge als zusammengeführtes PDF

extension DocumentPDFComposer {

    /// Erzeugt aus allen Anhängen (Scans/Fotos/PDFs) eines Dokuments ein
    /// mehrseitiges PDF in Anhang-Reihenfolge: Fotos und Scans werden als
    /// seitenfüllende Bilder gezeichnet, PDF-Anhänge werden seitenweise
    /// übernommen.
    static func makeAttachmentPDF(for document: OfficeDocument) -> URL? {
        let attachments = document.attachmentList
        guard !attachments.isEmpty else { return nil }

        // Anhang-Reihenfolge: erst alle Bilder/Scans als Seiten, dann die
        // Seiten jedes PDF-Anhangs.
        var pages: [CGPDFPage?] = []      // PDF-Seiten (nil-Platzhalter für Bilder)
        var images: [UIImage?] = []

        for attachment in attachments {
            if attachment.isPDF {
                guard let pdf = attachment.pdfDocument else { continue }
                for index in 0..<pdf.pageCount {
                    pages.append(pdf.page(at: index)?.pageRef)
                    images.append(nil)
                }
            } else if let image = attachment.image {
                pages.append(nil)
                images.append(image)
            }
        }
        guard !pages.isEmpty else { return nil }

        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // A4 (72 dpi)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let safeName = document.title
            .replacingOccurrences(of: "[/\\\\?%*:|\"<>\\n]", with: "-", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let data = renderer.pdfData { context in
            let cg = context.cgContext

            for (index, pdfPage) in pages.enumerated() {
                context.beginPage()
                let bounds = cg.boundingBoxOfClipPath

                if let pdfPage {
                    // PDF-Seite im Seitenverhältnis einpassen und zeichnen.
                    let mediaBox = pdfPage.getBoxRect(.mediaBox)
                    guard mediaBox.width > 0, mediaBox.height > 0 else { continue }
                    let scale = min(bounds.width / mediaBox.width,
                                    bounds.height / mediaBox.height)
                    let size = CGSize(width: mediaBox.width * scale,
                                      height: mediaBox.height * scale)
                    let origin = CGPoint(x: (bounds.width - size.width) / 2,
                                         y: (bounds.height - size.height) / 2)
                    cg.saveGState()
                    cg.translateBy(x: origin.x, y: origin.y + size.height)
                    cg.scaleBy(x: scale, y: -scale)
                    cg.drawPDFPage(pdfPage)
                    cg.restoreGState()
                } else if let image = images[index] {
                    // Foto/Scan seitenfüllend einpassen (contain).
                    let imageWidth = image.size.width * image.scale
                    let imageHeight = image.size.height * image.scale
                    guard imageWidth > 0, imageHeight > 0 else { continue }
                    let scale = min(bounds.width / imageWidth,
                                    bounds.height / imageHeight)
                    let size = CGSize(width: imageWidth * scale,
                                      height: imageHeight * scale)
                    let origin = CGPoint(x: (bounds.width - size.width) / 2,
                                         y: (bounds.height - size.height) / 2)
                    let rect = CGRect(origin: origin, size: size)
                    UIColor.white.setFill()
                    cg.fill(bounds)
                    image.draw(in: rect)
                }
            }
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safeName)-Anhaenge-\(Int(Date().timeIntervalSince1970)).pdf")
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }
}

// MARK: - E-Mail als PDF

enum MailPDFComposer {

    /// Erzeugt ein A4-PDF einer E-Mail mit Kopfdaten (Von, An, Datum, Betreff)
    /// und dem Nachrichtentext, damit Mails dauerhaft in der Ablage liegen.
    static func makeMailPDF(sender: String,
                            recipient: String,
                            sentAt: Date?,
                            subject: String,
                            body: String) -> Data? {
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSubject = subject.trimmingCharacters(in: .whitespaces)
        guard !trimmedBody.isEmpty || !trimmedSubject.isEmpty else { return nil }

        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // A4 (72 dpi)
        let margin: CGFloat = 52
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let data = renderer.pdfData { context in
            let cg = context.cgContext
            var pageNumber = 0

            func beginPage() {
                context.beginPage()
                pageNumber += 1

                let footerFont = UIFont.systemFont(ofSize: 8)
                let footerLeft = NSAttributedString(
                    string: "Mintfile · E-Mail-Ablage",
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

            beginPage()
            var y = margin

            y += drawWrapped(trimmedSubject.isEmpty ? "E-Mail" : trimmedSubject,
                             font: .boldSystemFont(ofSize: 22),
                             color: .black,
                             y: y)
            y += 20

            let metaFont = UIFont.systemFont(ofSize: 11)
            func meta(_ label: String, _ value: String) {
                guard !value.trimmingCharacters(in: .whitespaces).isEmpty else { return }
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

            if let sent = sentAt {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "de_DE")
                formatter.dateFormat = "d. MMMM yyyy, HH:mm"
                meta("Datum", formatter.string(from: sent))
            }
            meta("Von", sender.trimmingCharacters(in: .whitespaces))
            meta("An", recipient.trimmingCharacters(in: .whitespaces))

            cg.setStrokeColor(UIColor(white: 0.8, alpha: 1).cgColor)
            cg.setLineWidth(0.8)
            cg.move(to: CGPoint(x: margin, y: y))
            cg.addLine(to: CGPoint(x: pageRect.width - margin, y: y))
            cg.strokePath()
            y += 22

            guard !trimmedBody.isEmpty else { return }

            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = 4
            let text = NSAttributedString(
                string: trimmedBody,
                attributes: [
                    .font: UIFont.systemFont(ofSize: 12),
                    .foregroundColor: UIColor.darkGray,
                    .paragraphStyle: paragraph
                ])

            let framesetter = CTFramesetterCreateWithAttributedString(text as CFAttributedString)
            var location = 0
            while location < text.length {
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

        return data
    }
}

// MARK: - PDF-Anhänge

extension DocumentAttachment {

    var pdfDocument: PDFDocument? {
        guard isPDF else { return nil }
        return PDFDocument(data: pdfData)
    }

    /// Vorschau der ersten PDF-Seite für die Thumbnail-Galerie.
    var pdfThumbnail: UIImage? {
        guard let page = pdfDocument?.page(at: 0) else { return nil }
        return page.thumbnail(of: CGSize(width: 400, height: 566), for: .mediaBox)
    }
}
/// PDF-Betrachter für den Vollbild-Viewer der Anhänge.
struct PDFKitView: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.backgroundColor = .black
        view.document = document
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document !== document {
            uiView.document = document
        }
    }
}