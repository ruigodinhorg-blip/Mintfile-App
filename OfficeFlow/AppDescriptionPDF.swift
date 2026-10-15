//
//  AppDescriptionPDF.swift
//  OfficeFlow
//
//  Erzeugt eine PDF-Beschreibung der App (inkl. App-Logo) und
//  reicht sie über das Teilen-Menü weiter – zum Speichern oder
//  Versenden, z. B. als Überblick für Kollegen.
//

import UIKit

enum AppDescriptionPDF {

    /// Erzeugt die App-Beschreibung als DIN-A4-PDF und gibt die
    /// Datei-URL zurück (Teilen über ShareItem in ContentView).
    static func makePDF() -> URL? {
        // App-Version (aus den Projekteinstellungen) und Copyright-Jahr.
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
            as? String ?? "1.0"
        let year = Calendar.current.component(.year, from: Date())
        let copyright = "© \(year) Rui Godinho"

        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // DIN A4 (72 dpi)
        let margin: CGFloat = 56
        let contentWidth = pageRect.width - margin * 2
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Mintfile-Appbeschreibung.pdf")
        try? FileManager.default.removeItem(at: url)

        let data = renderer.pdfData { ctx in
            // Neue Seite beginnend mit Fußzeile.
            func newPage() {
                ctx.beginPage()
                let footerAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 8.5),
                    .foregroundColor: UIColor(white: 0.55, alpha: 1)
                ]
                let dateFormatter = DateFormatter()
                dateFormatter.locale = Locale(identifier: "de_DE")
                dateFormatter.dateStyle = .long
                let footer = "Mintfile · Version \(version) · \(copyright) · Stand: \(dateFormatter.string(from: Date()))"
                NSAttributedString(string: footer, attributes: footerAttrs).draw(
                    at: CGPoint(x: margin, y: pageRect.height - margin + 12)
                )
            }
            newPage()
            var y: CGFloat = margin

            // Neue Seite, wenn der Platz nicht reicht.
            func ensureSpace(_ needed: CGFloat) {
                if y + needed > pageRect.height - margin - 34 {
                    newPage()
                    y = margin
                }
            }

            func draw(_ text: String, font: UIFont, color: UIColor, spacingAfter: CGFloat, indent: CGFloat = 0) {
                let para = NSMutableParagraphStyle()
                para.lineBreakMode = .byWordWrapping
                para.lineSpacing = 3
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font, .foregroundColor: color, .paragraphStyle: para
                ]
                let attr = NSAttributedString(string: text, attributes: attrs)
                let size = attr.boundingRect(
                    with: CGSize(width: contentWidth - indent, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil
                ).size
                ensureSpace(size.height + spacingAfter)
                attr.draw(
                    with: CGRect(x: margin + indent, y: y, width: contentWidth - indent, height: ceil(size.height) + 4),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil
                )
                y += ceil(size.height) + spacingAfter
            }

            // MARK: Logo + Titel

            // Das echte App-Logo: abgerundet gezeichnet, wie auf dem
            // Homescreen. Erst den Asset-Katalog, dann die ins Bundle
            // gelegten Icon-Dateien probieren; als allerletzter Notbehelf
            // eine gezeichnete Nachbildung des Logos.
            let logoSide: CGFloat = 96
            let logoRect = CGRect(x: (pageRect.width - logoSide) / 2, y: y, width: logoSide, height: logoSide)
            if let icon = appIconImage() {
                UIGraphicsPushContext(ctx.cgContext)
                let clip = UIBezierPath(roundedRect: logoRect, cornerRadius: logoSide * 0.225)
                clip.addClip()
                icon.draw(in: logoRect)
                UIGraphicsPopContext()
            } else {
                drawFallbackLogo(in: logoRect)
            }
            y += logoSide + 18

            draw("Mintfile", font: .systemFont(ofSize: 32, weight: .bold),
                 color: UIColor(red: 0.08, green: 0.55, blue: 0.42, alpha: 1), spacingAfter: 4)
            draw("Deine Bürodokumente – gescannt, sortiert, erledigt.",
                 font: .systemFont(ofSize: 14, weight: .medium), color: .darkGray, spacingAfter: 4)
            draw("Version \(version) · \(copyright)",
                 font: .systemFont(ofSize: 11, weight: .semibold), color: UIColor(white: 0.45, alpha: 1), spacingAfter: 12)
            draw("Mintfile bringt die Büroablage aufs iPhone: Dokumente scannen, anlegen, wiederfinden und erledigen – mit Fälligkeiten, Briefen und Auswertungen. Alles wird lokal gespeichert und per iCloud zwischen iPhone und iPad synchronisiert.",
                 font: .systemFont(ofSize: 11.5), color: .darkGray, spacingAfter: 18)

            // MARK: Funktionsbereiche

            let sections: [(String, [String])] = [
                ("Dokumente & Ablage", [
                    "Dokumente mit Titel, Inhalt, Kategorie, Status und Schlagwörtern anlegen und verwalten",
                    "Automatische Aktenzeichen im Format JJJJ-NNN (z. B. 2026-047)",
                    "Physischer Ablageort pro Dokument (z. B. „Schrank B, Ordner 12“) mit Vorschlägen",
                    "Eigene Kategorien mit Name, Farbe und Symbol",
                    "Volltextsuche inkl. Aktenzeichen, Ablageort und erkanntem Scan-Text",
                    "Filter nach Status, Kategorie, Schlagwort und Ablageort; sortierbare Liste"
                ]),
                ("Scannen & Texterkennung", [
                    "Mehrseitiger Dokumentenscan mit automatischer Erkennung und Zuschnitt",
                    "Schnell-Scan direkt vom Startbildschirm",
                    "Texterkennung (OCR) macht Scans durchsuchbar",
                    "Erkannten Text lesen und kopieren",
                    "Automatische Schlagwort-Vorschläge aus gescannten Belegen"
                ]),
                ("Fälligkeiten & Erinnerungen", [
                    "Fälligkeitsliste mit roter Überfällig-Markierung",
                    "Monatskalender mit allen Fälligkeiten",
                    "Lokale Erinnerungen einige Tage vor der Fälligkeit",
                    "Wiederkehrende Fälligkeiten (wöchentlich, monatlich, jährlich)",
                    "Wöchentliche Zusammenfassung als Montags-Benachrichtigung",
                    "Startbildschirm-Widget mit Fälligkeitsanzahl und nächstem Termin"
                ]),
                ("Organisation im Alltag", [
                    "Favoriten für wichtige Dokumente",
                    "Duplizieren von Vorlagen und wiederkehrenden Unterlagen",
                    "Verknüpfte Dokumente für zusammengehörige Vorgänge",
                    "Kommentare und Notiz-Historie pro Dokument (auch im PDF-Export)",
                    "Papierkorb mit 30 Tagen Wiederherstellungsfrist"
                ]),
                ("Briefe & Serienbriefe", [
                    "Adressbuch für Empfänger, auch aus den iCloud-Kontakten",
                    "Briefvorlagen in DIN A4 mit Porto-Angabe nach neuer Norm",
                    "Serienbriefe an mehrere Empfänger mit Platzhaltern ({Name}, {Anrede})",
                    "Pro Empfänger ein individuelles DIN-A4-PDF"
                ]),
                ("Export, Druck & Backup", [
                    "PDF-Export von Dokumenten inkl. Kommentare",
                    "Anhänge als zusammengeführtes, mehrseitiges PDF",
                    "Drucken per AirPrint direkt aus der App",
                    "Backup aller Dokumente als ZIP mit CSV-Übersicht",
                    "Statistik-Bericht als PDF zum Exportieren oder Drucken"
                ]),
                ("Auswertung & Sicherheit", [
                    "Statistik-Dashboard: Dokumente pro Kategorie, Statusverteilung, Dokumente pro Monat",
                    "Optionale App-Sperre mit Face ID / Touch ID",
                    "iCloud-Synchronisierung zwischen iPhone und iPad"
                ])
            ]

            for (heading, bullets) in sections {
                ensureSpace(60)
                y += 6
                draw(heading, font: .systemFont(ofSize: 15, weight: .bold),
                     color: UIColor(red: 0.13, green: 0.75, blue: 0.55, alpha: 1), spacingAfter: 6)
                for bullet in bullets {
                    draw("•  " + bullet, font: .systemFont(ofSize: 11),
                         color: UIColor(white: 0.25, alpha: 1), spacingAfter: 5, indent: 10)
                }
            }

            // Copyright-Abschluss am Ende des Dokuments.
            y += 16
            ensureSpace(40)
            draw("Mintfile Version \(version)",
                 font: .systemFont(ofSize: 12, weight: .bold),
                 color: UIColor(red: 0.08, green: 0.55, blue: 0.42, alpha: 1), spacingAfter: 3)
            draw("\(copyright) · Alle Rechte vorbehalten.",
                 font: .systemFont(ofSize: 10.5), color: UIColor(white: 0.45, alpha: 1), spacingAfter: 0)

            // MARK: Fußzeile je Seite (wird bei newPage() gezeichnet)
        }

        try? data.write(to: url, options: Data.WritingOptions.atomic)
        return url
    }

    /// Lädt das echte App-Logo: erst über den Asset-Katalog, dann über
    /// die vom System ins Bundle gelegten Icon-PNGs (größte Datei).
    static func appIconImage() -> UIImage? {
        if let icon = UIImage(named: "AppIcon") {
            return icon
        }
        let bundlePath = Bundle.main.bundlePath
        guard let contents = try? FileManager.default.contentsOfDirectory(atPath: bundlePath) else {
            return nil
        }
        let iconFiles = contents
            .filter { $0.hasPrefix("AppIcon") && $0.hasSuffix(".png") }
            .sorted {
                (size(ofFile: bundlePath + "/" + $1) < size(ofFile: bundlePath + "/" + $0))
            }
        guard let iconFile = iconFiles.first else { return nil }
        let url = URL(fileURLWithPath: bundlePath).appendingPathComponent(iconFile)
        return UIImage(contentsOfFile: url.path)
    }

    private static func size(ofFile path: String) -> Int {
        (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
    }

    /// Gezeichnete Nachbildung des Logos (Mint-Hintergrund mit Ordner
    /// und Dokument), falls das echte Icon nicht geladen werden kann.
    /// Auch für andere PDF-Erzeuger (z. B. die Bedienungsanleitung) nutzbar.
    static func drawFallbackLogo(in rect: CGRect) {
        let mint = UIColor(red: 0.56, green: 0.84, blue: 0.72, alpha: 1)
        let dark = UIColor(white: 0.13, alpha: 1)

        mint.setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: rect.width * 0.225).fill()

        // Dokument mit Textzeilen.
        let docWidth: CGFloat = rect.width * 0.36
        let docHeight: CGFloat = rect.height * 0.44
        let docRect = CGRect(
            x: rect.midX - docWidth / 2,
            y: rect.minY + rect.height * 0.17,
            width: docWidth,
            height: docHeight
        )
        let doc = UIBezierPath(roundedRect: docRect, cornerRadius: 4)
        doc.lineWidth = 2.5
        UIColor.white.setFill()
        doc.fill()
        dark.setStroke()
        doc.stroke()

        dark.setFill()
        for line in 0..<3 {
            let lineWidth: CGFloat = (line == 2 ? docWidth * 0.4 : docWidth - 14)
            let lineRect = CGRect(
                x: docRect.minX + 7,
                y: docRect.minY + 10 + CGFloat(line) * 7.5,
                width: lineWidth,
                height: 2.5
            )
            UIBezierPath(roundedRect: lineRect, cornerRadius: 1).fill()
        }

        // Ordner, der das Dokument unten überlappt.
        let folderRect = CGRect(
            x: rect.midX - rect.width * 0.27,
            y: docRect.maxY - rect.height * 0.15,
            width: rect.width * 0.54,
            height: rect.height * 0.32
        )
        let folder = UIBezierPath(roundedRect: folderRect, cornerRadius: 6)
        mint.setFill()
        folder.fill()
        dark.setStroke()
        folder.lineWidth = 2.5
        folder.stroke()
    }
}