//
//  UserManualPDF.swift
//  OfficeFlow
//
//  Erzeugt die ausführliche Bedienungsanleitung als mehrseitiges
//  DIN-A4-PDF – mit Inhaltsverzeichnis, Kapiteln, Schritt-für-Schritt-
//  Anleitungen, Tipps, Kopf- und Fußzeilen mit Seitenzahlen.
//
//  Wichtig für die Darstellung: Jeder Text wird in ein exakt auf die
//  berechnete Texthöhe begrenztes Rechteck gezeichnet (gleiche Technik
//  wie im App-Beschreibungs-PDF). Ein übermäßig hohes Rechteck führt
//  dazu, dass der Text beim PDF-Rendering verworfen wird und die
//  Seiten leer bleiben.
//

import UIKit

enum UserManualPDF {

    // MARK: - Inhaltsmodell

    private enum Block {
        case paragraph(String)
        case steps([String])
        case bullets([String])
        case tip(String)
        case sub(String)
    }

    private struct Chapter {
        let title: String
        let blocks: [Block]
    }

    // MARK: - Erzeugung

    static func makePDF() -> URL? {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
            as? String ?? "1.0"
        let year = Calendar.current.component(.year, from: Date())
        let copyright = "© \(year) Rui Godinho"

        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // DIN A4 (72 dpi)
        let margin: CGFloat = 56
        let contentWidth = pageRect.width - margin * 2
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Mintfile-Bedienungsanleitung.pdf")
        try? FileManager.default.removeItem(at: url)

        let chapters = manualChapters()

        let data = renderer.pdfData { ctx in
            var pageNumber = 0
            var y: CGFloat = margin

            func drawHeader() {
                // Kleines Logo links, Titel daneben, Trennlinie darunter.
                let logoSide: CGFloat = 26
                let logoRect = CGRect(x: margin, y: margin - 14, width: logoSide, height: logoSide)
                if let icon = AppDescriptionPDF.appIconImage() {
                    UIGraphicsPushContext(ctx.cgContext)
                    UIBezierPath(roundedRect: logoRect, cornerRadius: logoSide * 0.225).addClip()
                    icon.draw(in: logoRect)
                    UIGraphicsPopContext()
                }
                let titleAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 9, weight: .semibold),
                    .foregroundColor: UIColor(white: 0.45, alpha: 1)
                ]
                NSAttributedString(string: "Mintfile · Bedienungsanleitung", attributes: titleAttrs)
                    .draw(at: CGPoint(x: margin + logoSide + 8, y: margin - 6))
                UIGraphicsPushContext(ctx.cgContext)
                let line = UIBezierPath()
                line.move(to: CGPoint(x: margin, y: margin + 18))
                line.addLine(to: CGPoint(x: margin + contentWidth, y: margin + 18))
                UIColor(white: 0.88, alpha: 1).setStroke()
                line.lineWidth = 0.75
                line.stroke()
                UIGraphicsPopContext()
            }

            func drawFooter() {
                let footerAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 8.5),
                    .foregroundColor: UIColor(white: 0.55, alpha: 1)
                ]
                let footer = "Mintfile Bedienungsanleitung · Version \(version) · \(copyright) · Seite \(pageNumber)"
                NSAttributedString(string: footer, attributes: footerAttrs).draw(
                    at: CGPoint(x: margin, y: pageRect.height - margin + 12)
                )
            }

            func newPage(withHeader: Bool = true) {
                ctx.beginPage()
                pageNumber += 1
                if withHeader { drawHeader() }
                drawFooter()
                y = withHeader ? margin + 36 : margin
            }

            func ensureSpace(_ needed: CGFloat) {
                if y + needed > pageRect.height - margin - 34 {
                    newPage()
                }
            }

            /// Misst die benötigte Höhe eines Texts bei gegebener Breite.
            func measure(_ text: String, font: UIFont, width: CGFloat) -> CGFloat {
                let para = NSMutableParagraphStyle()
                para.lineBreakMode = .byWordWrapping
                para.lineSpacing = 3
                let attr = NSAttributedString(
                    string: text,
                    attributes: [.font: font, .paragraphStyle: para]
                )
                return ceil(attr.boundingRect(
                    with: CGSize(width: width, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil
                ).size.height)
            }

            /// Zeichnet einen Textblock und rückt y entsprechend weiter.
            /// Das Zeichenrechteck ist exakt so hoch wie der gemessene
            /// Text – so bleibt das Rendering zuverlässig.
            func draw(_ text: String, font: UIFont, color: UIColor,
                      spacingAfter: CGFloat, indent: CGFloat = 0) {
                let width = contentWidth - indent
                let height = measure(text, font: font, width: width)
                ensureSpace(height + spacingAfter)
                let para = NSMutableParagraphStyle()
                para.lineBreakMode = .byWordWrapping
                para.lineSpacing = 3
                let attr = NSAttributedString(
                    string: text,
                    attributes: [.font: font, .foregroundColor: color, .paragraphStyle: para]
                )
                attr.draw(
                    with: CGRect(x: margin + indent, y: y, width: width, height: height + 4),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil
                )
                y += height + spacingAfter
            }

            let mint = UIColor(red: 0.08, green: 0.55, blue: 0.42, alpha: 1)
            let brightMint = UIColor(red: 0.13, green: 0.75, blue: 0.55, alpha: 1)
            let body = UIColor(white: 0.25, alpha: 1)
            let secondary = UIColor(white: 0.42, alpha: 1)

            func chapter(_ number: Int, _ title: String) {
                ensureSpace(80)
                y += 12
                draw("\(number).  \(title)",
                     font: .systemFont(ofSize: 17, weight: .bold),
                     color: mint, spacingAfter: 6)
                UIGraphicsPushContext(ctx.cgContext)
                let line = UIBezierPath()
                line.move(to: CGPoint(x: margin, y: y + 4))
                line.addLine(to: CGPoint(x: margin + contentWidth, y: y + 4))
                brightMint.setStroke()
                line.lineWidth = 1.5
                line.stroke()
                UIGraphicsPopContext()
                y += 16
            }

            func sub(_ title: String) {
                ensureSpace(50)
                y += 4
                draw(title, font: .systemFont(ofSize: 12.5, weight: .semibold),
                     color: .darkGray, spacingAfter: 6)
            }

            func paragraph(_ text: String) {
                draw(text, font: .systemFont(ofSize: 10.5), color: body, spacingAfter: 8)
            }

            func steps(_ items: [String]) {
                for (index, item) in items.enumerated() {
                    let textWidth = contentWidth - 26
                    let textHeight = measure(item, font: .systemFont(ofSize: 10.5), width: textWidth)
                    // Platz für den kompletten Schritt reservieren, damit
                    // Nummer und Text immer auf derselben Seite stehen.
                    ensureSpace(textHeight + 9)
                    // Fette Schritt-Nummer links, Text rechts.
                    let numPara = NSMutableParagraphStyle()
                    numPara.lineSpacing = 3
                    NSAttributedString(string: "\(index + 1).", attributes: [
                        .font: UIFont.systemFont(ofSize: 10.5, weight: .bold),
                        .foregroundColor: mint,
                        .paragraphStyle: numPara
                    ]).draw(at: CGPoint(x: margin, y: y))
                    draw(item, font: .systemFont(ofSize: 10.5), color: body,
                         spacingAfter: 9, indent: 26)
                }
            }

            func bullets(_ items: [String]) {
                for item in items {
                    draw("•  " + item, font: .systemFont(ofSize: 10.5),
                         color: body, spacingAfter: 6, indent: 10)
                }
            }

            func tip(_ text: String) {
                let fullText = "Tipp: " + text
                let textHeight = measure(fullText, font: .italicSystemFont(ofSize: 10.5),
                                         width: contentWidth - 28)
                let boxHeight = textHeight + 20
                ensureSpace(boxHeight + 12)
                UIGraphicsPushContext(ctx.cgContext)
                let box = UIBezierPath(roundedRect: CGRect(x: margin, y: y, width: contentWidth, height: boxHeight),
                                       cornerRadius: 8)
                UIColor(red: 0.13, green: 0.75, blue: 0.55, alpha: 0.10).setFill()
                box.fill()
                UIGraphicsPopContext()
                draw(fullText, font: .italicSystemFont(ofSize: 10.5),
                     color: secondary, spacingAfter: 12, indent: 14)
                // Restliche Box-Höhe berücksichtigen.
                y += max(0, boxHeight - textHeight - 12)
            }

            // MARK: Titelseite

            newPage(withHeader: false)

            // Echtes App-Logo, wie auf dem Homescreen.
            let logoSide: CGFloat = 96
            let logoRect = CGRect(x: (pageRect.width - logoSide) / 2, y: y, width: logoSide, height: logoSide)
            if let icon = AppDescriptionPDF.appIconImage() {
                UIGraphicsPushContext(ctx.cgContext)
                UIBezierPath(roundedRect: logoRect, cornerRadius: logoSide * 0.225).addClip()
                icon.draw(in: logoRect)
                UIGraphicsPopContext()
            } else {
                AppDescriptionPDF.drawFallbackLogo(in: logoRect)
            }
            y += logoSide + 18

            draw("Bedienungsanleitung", font: .systemFont(ofSize: 30, weight: .bold),
                 color: mint, spacingAfter: 4)
            draw("Mintfile – Deine Bürodokumente, gescannt, sortiert, erledigt.",
                 font: .systemFont(ofSize: 13, weight: .medium), color: .darkGray, spacingAfter: 4)
            draw("Version \(version) · \(copyright)",
                 font: .systemFont(ofSize: 11, weight: .semibold),
                 color: UIColor(white: 0.45, alpha: 1), spacingAfter: 14)

            paragraph("Diese Anleitung erklärt Schritt für Schritt alle Funktionen von Mintfile: Dokumente anlegen und scannen, Fälligkeiten und Erinnerungen im Blick behalten, Briefe und Serienbriefe schreiben, auswerten, exportieren und die App sicher nutzen. Die Kapitel sind aufgebaut wie ein typischer Arbeitstag mit der App – vom ersten Dokument bis zum ZIP-Backup.")

            // Inhaltsverzeichnis
            y += 8
            draw("Inhalt", font: .systemFont(ofSize: 13, weight: .bold), color: mint, spacingAfter: 8)
            for (index, chapterDef) in chapters.enumerated() {
                draw("\(index + 1)  \(chapterDef.title)",
                     font: .systemFont(ofSize: 10.5), color: body, spacingAfter: 5, indent: 6)
            }

            // MARK: Kapitel

            for (index, chapterDef) in chapters.enumerated() {
                chapter(index + 1, chapterDef.title)
                for block in chapterDef.blocks {
                    switch block {
                    case .paragraph(let text): paragraph(text)
                    case .steps(let items): steps(items)
                    case .bullets(let items): bullets(items)
                    case .tip(let text): tip(text)
                    case .sub(let text): sub(text)
                    }
                }
            }

            // Abschluss
            y += 14
            ensureSpace(50)
            draw("Mintfile Version \(version)",
                 font: .systemFont(ofSize: 12, weight: .bold), color: mint, spacingAfter: 3)
            draw("\(copyright) · Alle Rechte vorbehalten.",
                 font: .systemFont(ofSize: 10.5), color: UIColor(white: 0.45, alpha: 1), spacingAfter: 0)
        }

        try? data.write(to: url, options: Data.WritingOptions.atomic)
        return url
    }

    // MARK: - Anleitungstext

    private static func manualChapters() -> [Chapter] {
        [
            Chapter(title: "Willkommen bei Mintfile", blocks: [
                .paragraph("Mintfile ist die digitale Büroablage für dein iPhone und iPad: Dokumente werden angelegt, gescannt, verschlagwortet und wieder gefunden – mit Fälligkeiten, Erinnerungen, Briefen und Auswertungen. Alles wird auf dem Gerät gespeichert und über iCloud automatisch zwischen iPhone und iPad synchronisiert, sobald die Synchronisierung nach dem ersten erfolgreichen Start freigeschaltet ist."),
                .sub("So startest du"),
                .steps([
                    "Öffne Mintfile. Ist die App-Sperre aktiviert, entsperrest du zuerst mit Face ID oder Touch ID.",
                    "Auf dem Startbildschirm siehst du oben die Übersichtskarte, darunter Favoriten, den Schnell-Scan-Button, die Fälligkeiten und die Dokumentliste.",
                    "Lege dein erstes Dokument mit dem Plus-Knopf („Neues Dokument“) an oder scanne es direkt mit dem Schnell-Scan."
                ]),
                .tip("Beim ersten Start enthält die App fünf Beispieldokumente zum Ausprobieren. Sie lassen sich wie normale Dokumente bearbeiten oder in den Papierkorb legen.")
            ]),

            Chapter(title: "Der Startbildschirm im Überblick", blocks: [
                .paragraph("Der Startbildschirm ist von oben nach unten in klar getrennte Bereiche gegliedert. Alle Bereiche arbeiten mit derselben Dokumentliste – Filter und Suche wirken überall gleichzeitig."),
                .bullets([
                    "Übersichtskarte: drei Zahlen auf einen Blick – Gesamt, In Bearbeitung und Fällig.",
                    "Favoriten-Karte: alle mit dem Stern markierten Dokumente, antippbar zum Öffnen.",
                    "Schnell-Scan: großer Button, der die Dokumentenscan-Kamera direkt öffnet.",
                    "Fälligkeiten: alle anstehenden und überfälligen Termine sortiert nach Datum, überfällige Einträge rot. Mit dem Kalender-Symbol öffnet sich der Fälligkeits-Kalender.",
                    "Filterleiste: Chips für Status, Kategorie, Schlagwörter und Ablageorte.",
                    "Dokumentliste: alle Dokumente als kompakte Zeilen mit Symbol, Titel, Aktenzeichen, Kategorie, Ablageort, Datum und Status."
                ]),
                .sub("Die Toolbar"),
                .paragraph("Oben in der Leiste findest du links die Bereiche Papierkorb (mit rotem Zähler-Badge), Auto-Ablage, Kategorien verwalten, Auswertung, Briefe und Vorlagen. Rechts liegen die Werkzeuge: das PDF-Menü mit Bedienungsanleitung (dieses Dokument) und App-Beschreibung, Startbildschirm anpassen, Backup als ZIP, Sortieren, Sicherheit, Auswählen und der Plus-Knopf für neue Dokumente."),
                .sub("Startbildschirm anpassen"),
                .steps([
                    "Tippe in der Toolbar auf das Regler-Symbol („Startbildschirm anpassen“).",
                    "Schalte Sektionen ab, die du nicht brauchst: Favoriten, Schnell-Scan, Fälligkeiten und die Filterleiste lassen sich einzeln ein- und ausschalten.",
                    "Ändere die Reihenfolge mit den Pfeil-Tasten neben jeder Sektion – oben steht, was zuerst erscheint.",
                    "Mit „Standard-Reihenfolge wiederherstellen“ setzt du alles auf den Auslieferungszustand zurück.",
                    "Der Startbildschirm baut sich ab dem nächsten Öffnen genau so auf – die Einstellung bleibt dauerhaft gespeichert."
                ]),
                .tip("Abschaltbare Sektionen (etwa Favoriten) erscheinen automatisch erst wieder, sobald Inhalte dafür vorhanden sind – leere Bereiche stören den Blick nie.")
            ]),

            Chapter(title: "Dokumente suchen, filtern und sortieren", blocks: [
                .paragraph("Die Volltextsuche durchsucht Titel, Inhalt, Schlagwörter, Aktenzeichen, den physischen Ablageort und sogar den per Texterkennung erfassten Inhalt von Scans und Foto-Anhängen. So findest du auch gescannte Belege über das, was auf ihnen steht."),
                .steps([
                    "Tippe oben in das Suchfeld „Dokumente durchsuchen“ und gib einen Begriff ein – z. B. eine Rechnungsnummer oder einen Firmennamen.",
                    "Die Liste filtert sich während der Eingabe. Die Suchleiste lässt sich durch Runterziehen an den Anfang holen.",
                    "Zum Eingrenzen tippe auf einen oder mehrere Filter-Chips: Status, Kategorie, Schlagwörter oder Ablageort. Ein weiterer Tipp auf den ausgewählten Chip hebt die Auswahl wieder auf.",
                    "Alle Filter und die Suche lassen sich beliebig kombinieren – etwa Status „In Bearbeitung“ plus Kategorie „Rechnungen“ plus Schlagwort „dringend“."
                ]),
                .sub("Sortieren"),
                .steps([
                    "Tippe in der Toolbar auf das Sortier-Symbol (Pfeile auf/ab).",
                    "Wähle zwischen Neueste zuerst, Älteste zuerst, Titel A–Z und Fälligkeit.",
                    "Die gewählte Sortierung bleibt bis zum App-Neustart erhalten und gilt auch für die Mehrfachauswahl."
                ])
            ]),

            Chapter(title: "Dokumente anlegen", blocks: [
                .steps([
                    "Tippe rechts oben auf den Plus-Knopf („Neues Dokument“).",
                    "Gib Titel und Inhalt ein. Optional: Wähle oben eine Dokumentvorlage, dann sind Titel, Kategorie, Schlagwörter und Standardinhalt schon vorausgefüllt.",
                    "Wähle Kategorie und Status (Neu, In Bearbeitung, Genehmigt, Archiviert). Brauchst du eine neue Kategorie, tippe im Kategorie-Feld auf „Neue Kategorie …“ – sie wird sofort angelegt und ausgewählt.",
                    "Trage bei Bedarf Schlagwörter ein (durch Kommas getrennt) – die App macht dazu Vorschläge.",
                    "Setze optional eine Fälligkeit und aktiviere eine Erinnerung.",
                    "Trage optional den physischen Ablageort ein (z. B. „Schrank B, Ordner 12“) – bereits vergebene Orte werden als Vorschläge angezeigt.",
                    "Tippe auf Speichern. Das Dokument erhält automatisch ein fortlaufendes Aktenzeichen im Format JJJJ-NNN (z. B. 2026-047) und erscheint sofort in der Liste."
                ]),
                .tip("Das Aktenzeichen wird beim Anlegen automatisch vergeben und ist in die Suche einbezogen – so lassen sich Dokumente auch über die Nummer wiederfinden.")
            ]),

            Chapter(title: "Dokumente bearbeiten und organisieren", blocks: [
                .steps([
                    "Tippe in der Liste auf ein Dokument, um die Detailansicht zu öffnen.",
                    "Dort kannst du alle Felder bearbeiten: Titel, Inhalt, Kategorie, Status, Schlagwörter, Fälligkeit, Ablageort und Erinnerung.",
                    "Statusänderungen werden sofort gespeichert und in der Übersichtskarte gezählt."
                ]),
                .bullets([
                    "Favorit: Mit dem Stern wird ein wichtiges Dokument in die Favoriten-Karte auf dem Startbildschirm geholt.",
                    "Duplizieren: Erstellt eine Kopie mit dem Zusatz „(Kopie)“ – inklusive Kategorie, Schlagwörtern, Inhalt und Anhängen. Erreichbar über das Menü im Detail und das Kontextmenü der Liste.",
                    "Verknüpfen: Verknüpft zusammengehörige Dokumente (z. B. Angebot und Rechnung). Die Verknüpfung ist beidseitig und antippbar.",
                    "Kommentare: Hänge zeitgestempelte Notizen an (z. B. „Kollegen am 12.10. vorgelegt“). Kommentare erscheinen auch im PDF-Export.",
                    "Löschen: Gelöschte Dokumente landen für 30 Tage im Papierkorb und können dort wiederhergestellt werden."
                ]),
                .tip("Bei Dokumenten mit wiederkehrender Fälligkeit (wöchentlich, monatlich, jährlich) legt die App automatisch das nächste Dokument mit verschobener Fälligkeit an, sobald du den Status auf Genehmigt oder Archiviert setzt.")
            ]),

            Chapter(title: "Scannen und Anhänge verwalten", blocks: [
                .paragraph("Mintfile nutzt die Dokumentenscan-Kamera von iOS: Seiten werden automatisch erkannt, gerade gerückt und zugeschnitten. Die Texterkennung (OCR) läuft komplett auf dem Gerät – gescannte Belege werden dadurch voll durchsuchbar."),
                .sub("Schnell-Scan vom Startbildschirm"),
                .steps([
                    "Tippe auf den Schnell-Scan-Button.",
                    "Scanne eine oder mehrere Seiten – die Kamera erkennt Seiten automatisch.",
                    "Im anschließenden minimalen Formular ist der Titel schon mit dem heutigen Datum vorausgefüllt; passe ihn an und wähle Kategorie und Schlagwörter.",
                    "Tippe auf Speichern – das Dokument wird mit allen gescannten Seiten als Anhänge angelegt."
                ]),
                .sub("Anhänge im Dokument"),
                .steps([
                    "Öffne ein Dokument und scrolle zum Anhänge-Bereich. Dort scannst du weitere Seiten oder fügst Fotos aus der Foto-Mediathek hinzu.",
                    "Anhänge erscheinen als Thumbnail-Galerie; antippen öffnet die Vollbildansicht.",
                    "Ziehe die Thumbnails im Bearbeiten-Modus, um die Reihenfolge zu ändern – sie bestimmt auch die Seitenfolge im zusammengeführten PDF.",
                    "Über den PDF-Button im Anhänge-Bereich erzeugst du ein mehrseitiges PDF aus allen Anhängen und teilst oder druckst es."
                ]),
                .sub("Erkannten Text nutzen"),
                .bullets([
                    "Der erkannte Text jedes Scans wird automatisch gespeichert und in die Volltextsuche einbezogen.",
                    "Im Detail zeigt ein aufklappbarer Bereich den erkannten Text – mit Kopieren-Button für die Zwischenablage.",
                    "Aus dem erkannten Text schlägt die App passende Schlagwörter vor (z. B. Rechnungsnummern, Firmen im Kopfbereich), die du im Formular mit einem Tipp übernimmst."
                ])
            ]),

            Chapter(title: "Fälligkeiten, Kalender und Erinnerungen", blocks: [
                .paragraph("Alle Dokumente mit Fälligkeit – außer Genehmigt und Archiviert – erscheinen in der Fälligkeiten-Sektion, sortiert nach Datum. Überfällige Einträge sind rot markiert („Seit X Tagen“), anstehende orange."),
                .sub("Fälligkeits-Kalender"),
                .steps([
                    "Tippe in der Fälligkeiten-Sektion auf das Kalender-Symbol.",
                    "Der Monatskalender zeigt jeden Tag mit Fälligkeit als Punkt: rot für überfällig, orange für anstehend.",
                    "Tippe auf einen Tag, um die an diesem Tag fälligen Dokumente zu sehen und direkt zu öffnen.",
                    "Blättere mit den Pfeilen zwischen den Monaten."
                ]),
                .sub("Erinnerungen"),
                .steps([
                    "Öffne ein Dokument und aktiviere die Erinnerung im Detail.",
                    "Erlaube Mintfile beim ersten Mal, Mitteilungen zu senden.",
                    "Die App plant lokale Benachrichtigungen einige Tage vor der Fälligkeit und zusätzlich beim Überschreiten. Wird das Dokument erledigt, verschwindet die Erinnerung automatisch."
                ]),
                .sub("Wöchentliche Zusammenfassung"),
                .paragraph("In den Sicherheitseinstellungen lässt sich eine wöchentliche Zusammenfassung einschalten: Jeden Montagmorgen erhältst du eine Benachrichtigung mit der Zahl der in der Woche fälligen Dokumente (z. B. „3 Fälligkeiten diese Woche – die nächste am Mittwoch“). Liegt nichts an, kommt keine Benachrichtigung."),
                .tip("Das Startbildschirm-Widget zeigt zusätzlich die Fälligkeitsanzahl und den nächsten Termin, ohne die App zu öffnen (siehe Kapitel 16).")
            ]),

            Chapter(title: "Die Auto-Ablage", blocks: [
                .paragraph("Die Auto-Ablage nimmt Text von Dokumenten oder kompletten E-Mails entgegen und ordnet ihn automatisch ein: Absender, Empfänger, Betreff, Datum, Titel, Kategorie und Fälligkeit werden erkannt. Bei E-Mails wird die Nachricht beim Ablegen zusätzlich als PDF gespeichert und dem Dokument angehängt."),
                .steps([
                    "Öffne über die Toolbar die Auto-Ablage.",
                    "Wähle oben, ob du ein Dokument oder eine E-Mail ablegen möchtest.",
                    "Füge den Text in das Feld ein – bei einer E-Mail am besten komplett mit Von, An, Betreff und Datum.",
                    "Die App analysiert sofort: Von/An/Betreff/Datum werden in die Felder übernommen, der Betreff wird zum Titel, die Kategorie nach Namen erkannt (z. B. „Rechnung“, „Vertrag“) und Formulierungen wie „fällig am 12.11.2026“ setzen die Fälligkeit.",
                    "Begriffe wie „dringend“ oder „wichtig“ im Text werden automatisch als Schlagwörter übernommen.",
                    "Prüfe die Details, ergänze bei Bedarf Inhalt und Schlagwörter und tippe auf Ablegen.",
                    "Bei E-Mails wird die Nachricht als PDF in der Ablage gespeichert und dem Dokument beigefügt."
                ]),
                .tip("Stimmt eine automatische Einordnung nicht, tippe einfach auf „Automatisch einordnen“ noch einmal oder korrigiere das Feld von Hand – gespeichert wird erst beim Ablegen.")
            ]),

            Chapter(title: "Briefe, Briefvorlagen und Serienbriefe", blocks: [
                .paragraph("Der Briefe-Bereicht erstellt klassische Geschäftsbriefe als DIN-A4-PDF – mit Adressblock, Betreff, Brieftext und Porto-Feld nach der neuen Norm."),
                .steps([
                    "Öffne über die Toolbar den Briefe-Bereich.",
                    "Lege einen neuen Brief an und wähle den Empfänger aus dem Adressbuch – die Adressfelder füllen sich automatisch.",
                    "Gib Betreff und Brieftext ein oder wähle eine Briefvorlage als Grundgerüst.",
                    "Wähle das Porto (neue Norm, DIN A4).",
                    "Erzeuge das Brief-PDF und teile es oder drucke es direkt per AirPrint."
                ]),
                .sub("Briefvorlagen"),
                .steps([
                    "Öffne den Briefvorlagen-Bereich im Briefe-Bereich.",
                    "Lege eine Vorlage mit Betreff, Brieftext-Grundgerüst und Porto-Vorauswahl an.",
                    "Im Brief-Editor wählst du die Vorlage – Betreff, Text und Porto sind vorausgefüllt, der Empfänger bleibt frei."
                ]),
                .sub("Serienbriefe"),
                .steps([
                    "Wähle im Serienbrief mehrere Empfänger gleichzeitig aus dem Adressbuch.",
                    "Nutze Platzhalter im Brieftext: {Name} und {Anrede} werden pro Empfänger ersetzt.",
                    "Erzeuge den Seriendruck: Für jeden Empfänger entsteht ein individuelles DIN-A4-PDF mit richtigem Adressblock.",
                    "Gib den Stapel über das Teilen-Menü weiter oder lege ihn direkt in die Druckwarteschlange."
                ])
            ]),

            Chapter(title: "Adressbuch und iCloud-Kontakte", blocks: [
                .paragraph("Das Adressbuch verwaltet die Empfänger für Briefe und Serienbriefe. Zusätzlich lassen sich Kontakte direkt aus den iCloud-Kontakten übernehmen."),
                .steps([
                    "Öffne das Adressbuch über den Briefe-Bereich.",
                    "Lege einen Kontakt an: Name, Straße, PLZ und Ort.",
                    "Vorhandene Kontakte lassen sich bearbeiten oder löschen.",
                    "Für den Schnellstart: Tippe auf Kontakte importieren und wähle Kontakte aus deiner iCloud-Kontaktliste (beim ersten Mal erlaubst du den Zugriff)."
                ])
            ]),

            Chapter(title: "Dokumentvorlagen", blocks: [
                .paragraph("Wiederkehrende Dokumente – Wartungsverträge, Monatsberichte, Standardschreiben – legst du einmal als Vorlage an und erzeugst daraus jederzeit neue Dokumente mit vorausgefüllten Feldern."),
                .steps([
                    "Öffne über die Toolbar den Vorlagen-Bereich.",
                    "Lege eine Vorlage an: Titel, Kategorie, Schlagwörter und Standardinhalt.",
                    "Beim Anlegen eines neuen Dokuments wählst du oben im Formular die Vorlage – alle Felder sind vorausgefüllt, nur der individuelle Inhalt wird ergänzt.",
                    "Vorlagen lassen sich jederzeit bearbeiten oder löschen."
                ])
            ]),

            Chapter(title: "Kategorien verwalten", blocks: [
                .steps([
                    "Öffne über die Toolbar „Kategorien verwalten“ (auf dem iPad in der Seitenleiste).",
                    "Lege eigene Kategorien an und gib ihnen Name, Farbe und Symbol.",
                    "Bearbeite oder lösche bestehende Kategorien nach Bedarf.",
                    "Die eigenen Kategorien erscheinen automatisch im Anlege-Formular und als Filter-Chips auf dem Startbildschirm."
                ]),
                .paragraph("Schneller Weg direkt aus dem Formular: Im Anlege- und Bearbeitungsformular enthält das Kategorie-Feld den Eintrag „Neue Kategorie …“. Damit legst du eine Kategorie an, ohne die laufende Dokument-Erfassung zu verlassen – nach dem Sichern ist sie sofort ausgewählt."),
                .tip("Die Kategorienamenerkennung der Auto-Ablage kennt auch deine eigenen Kategorien – ein Dokument mit dem Wort „Wartung“ landet so automatisch in der passenden Kategorie.")
            ]),

            Chapter(title: "Auswertung und Berichte", blocks: [
                .paragraph("Die Auswertung zeigt deine Ablage in Zahlen – alles lokal aus den vorhandenen Daten berechnet:"),
                .bullets([
                    "Dokumente pro Kategorie als Balkendiagramm.",
                    "Statusverteilung: Wie viel liegt in Bearbeitung, wie viel ist erledigt?",
                    "Dokumente pro Monat: dein Ablaufaufkommen im Jahresverlauf.",
                    "Durchschnittliche Bearbeitungsdauer der Dokumente."
                ]),
                .steps([
                    "Öffne über die Toolbar die Auswertung.",
                    "Mit dem Export-Button erzeugst du einen PDF-Bericht der Kennzahlen und teilst oder speicherst ihn.",
                    "Mit dem Drucken-Button landet derselbe Bericht direkt im AirPrint-Druckdialog."
                ])
            ]),

            Chapter(title: "Exportieren, drucken und Backup", blocks: [
                .bullets([
                    "Dokument-PDF: Im Detail erzeugst du ein PDF mit Titel, Metadaten, Inhalt und der kompletten Kommentar-Historie – zum Teilen oder Drucken.",
                    "Anhänge-PDF: Alle Scans und Foto-Anhänge eines Dokuments als zusammengeführtes, mehrseitiges PDF in Anhang-Reihenfolge.",
                    "Mehrfachauswahl: Über „Auswählen“ markierst du mehrere Dokumente und exportierst sie als ein PDF oder druckst sie mit einem Tipp.",
                    "Backup als ZIP: Der Backup-Knopf in der Toolbar erzeugt eine ZIP-Datei mit allen Dokumenten – pro Dokument ein Ordner mit PDF-Export und Anhängen, dazu eine CSV-Übersicht (Titel, Aktenzeichen, Kategorie, Status, Schlagwörter, Fälligkeit, Ablageort), die sich in Excel oder Numbers öffnen lässt."
                ]),
                .steps([
                    "Tippe in der Toolbar auf das PDF-Symbol und wähle „Bedienungsanleitung“ bzw. das Archiv-Symbol („Backup als ZIP“).",
                    "Warte kurz, bis das Backup erzeugt ist (Fortschritts-Hinweis erscheint).",
                    "Im Teilen-Menü speicherst du die ZIP-Datei in Dateien oder schickst sie an einen sicheren Ort."
                ]),
                .tip("Erstelle das ZIP-Backup regelmäßig – z. B. einmal im Monat. Es enthält unabhängig von iCloud alle Dokumente und Anhänge in einer Datei.")
            ]),

            Chapter(title: "Sicherheit und Datenschutz", blocks: [
                .sub("App-Sperre mit Face ID / Touch ID"),
                .steps([
                    "Tippe in der Toolbar auf das Schloss-Symbol (Sicherheit).",
                    "Aktiviere die App-Sperre und erlaube Face ID bzw. Touch ID.",
                    "Ab jetzt ist die App beim Start gesperrt und verriegelt sich automatisch, sobald du sie in den Hintergrund schickst.",
                    "Nach erfolgreicher Authentifizierung kommst du an deine Dokumente."
                ]),
                .sub("Wöchentliche Zusammenfassung"),
                .paragraph("Derselbe Bildschirm enthält den Umschalter für die wöchentliche Fälligkeits-Zusammenfassung (siehe Kapitel 7)."),
                .sub("Daten und Synchronisierung"),
                .paragraph("Alle Daten liegen in deiner persönlichen iCloud und auf dem Gerät – nicht auf fremden Servern. Die Synchronisierung startet nach dem ersten erfolgreichen Öffnen der App und verteilt Dokumente, Kategorien, Briefe und Kontakte automatisch auf alle Geräte mit derselben iCloud. Sollte ein Gerät mit der Synchronisierung Schwierigkeiten haben, schaltet die App sie von selbst ab, damit sie immer zuverlässig öffnet – deine Daten bleiben erhalten."),
                .sub("Notmodus und Diagnose"),
                .paragraph("Startet die App mehrmals hintereinander nicht korrekt, zeigt sie einen Diagnose-Hinweis (orange Banner) bzw. im Extremfall einen Notmodus-Bildschirm mit „Erneut versuchen“. Im Notbetrieb läuft die App mit reduzierter Datenstruktur, damit sie wenigstens öffnet; die gespeicherten Dokumente werden nicht gelöscht. Nach einem stabilen Start schaltet die App automatisch auf die volle Datenstruktur zurück."),
                .tip("Bleibt ein Problem bestehen: Erstelle zuerst ein ZIP-Backup und starte das Gerät neu, bevor du weitere Schritte unternimmst.")
            ]),

            Chapter(title: "Widget und iPad", blocks: [
                .sub("Startbildschirm-Widget"),
                .steps([
                    "Drücke den Startbildschirm lange, tippe auf das Plus-Symbol und suche „Mintfile“.",
                    "Wähle die kleine oder mittlere Größe und füge das Widget hinzu.",
                    "Es zeigt die Anzahl der fälligen Dokumente und die nächste Fälligkeit mit Titel und Datum. Ein Tipp öffnet direkt die App.",
                    "Die Widget-Daten werden beim Schließen der App automatisch aktualisiert."
                ]),
                .sub("iPad"),
                .paragraph("Mintfile läuft auf dem iPad mit angepasstem Layout: Papierkorb, Auto-Ablage, Kategorien, Auswertung, Briefe und Vorlagen liegen in einer Seitenleiste links, die Dokumentliste füllt die rechte Spalte mit allen Funktionen (Suche, Filter, Schnell-Scan, Mehrfachauswahl, Toolbar-Aktionen). Auch „Startbildschirm anpassen“ funktioniert dort und ordnet die Sektionen in der Detailspalte um. Alle Ausrichtungen werden unterstützt; die Daten synchronisieren sich wie auf dem iPhone über iCloud.")
            ]),

            Chapter(title: "Tipps und Problemlösungen", blocks: [
                .bullets([
                    "Dokument nicht gefunden? Alle Filter und die Suche zurücksetzen: Auf den Chip „Alle“ tippen und das Suchfeld leeren.",
                    "Erkannter Scan-Text ist fehlerhaft? Die Texterkennung hängt von der Bildqualität ab – Seite flach, gut ausgeleuchtet und komplett innerhalb des Rahmens neu scannen.",
                    "Keine Benachrichtigungen? In den iOS-Einstellungen unter Mitteilungen → Mintfile erlauben.",
                    "Synchronisierung läuft nicht? Prüfen, ob iCloud in den iOS-Einstellungen aktiviert ist und Internetverbindung besteht; die App einmal schließen und neu öffnen.",
                    "Papierkorb: Gelöschte Dokumente bleiben 30 Tage wiederherstellbar und werden danach endgültig entfernt.",
                    "Aktenzeichen suchen: Die Nummer (z. B. 2026-047) lässt sich direkt ins Suchfeld eingeben.",
                    "Beispieldokumente entfernen: Die fünf Beispiel-Dokumente einfach in den Papierkorb legen.",
                    "Startbildschirm wieder aufräumen: „Startbildschirm anpassen“ → „Standard-Reihenfolge wiederherstellen“.",
                    "Vor dem Gerätewechsel oder zur Sicherheit: ZIP-Backup erstellen (Kapitel 14).",
                    "App startet nicht? Der Notmodus greift automatisch – dort „Erneut versuchen“ tippen, die App vollständig schließen und erneut öffnen."
                ]),
                .paragraph("Diese Anleitung liegt immer aktuell in der App: Toolbar → PDF-Symbol → „Bedienungsanleitung“. Die App-Beschreibung als Kurzübersicht für Kollegen findest du im selben Menü.")
            ])
        ]
    }
}