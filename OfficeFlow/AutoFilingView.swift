//
//  AutoFilingView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData

/// Formular zum automatisierten Ablagen von Dokumenten und E-Mails.
/// Eingefügter Text wird analysiert (Absender, Betreff, Fälligkeit,
/// Kategorie) und – bei E-Mails – zusätzlich als PDF in der Ablage gespeichert.
struct AutoFilingView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \DocumentCategory.createdAt)
    private var customCategories: [DocumentCategory]

    enum EntryKind: String, CaseIterable, Identifiable {
        case dokument = "Dokument"
        case mail = "E-Mail"
        var id: String { rawValue }
    }

    @State private var kind: EntryKind = .mail
    @State private var rawText = ""
    @State private var title = ""
    @State private var sender = ""
    @State private var recipient = ""
    @State private var subject = ""
    @State private var mailDate = Date()
    @State private var content = ""
    @State private var category: DocCategory = .builtIn(.sonstiges)
    @State private var tagsText = ""
    @State private var hasDueDate = false
    @State private var dueDate = Date().addingTimeInterval(7 * 86400)
    @State private var hasParsedBefore = false
    @State private var savedTitle: String?

    private var allCategories: [DocCategory] {
        Category.allCases.map { DocCategory.builtIn($0) }
            + customCategories.map { DocCategory.custom($0) }
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty
            && !(kind == .mail && content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                 && rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        NavigationStack {
            if let saved = savedTitle {
                successView(saved)
            } else {
                formView
            }
        }
    }

    // MARK: - Formular

    private var formView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Art", selection: $kind.animation()) {
                    ForEach(EntryKind.allCases) { k in
                        Label(k.rawValue, systemImage: k == .mail ? "envelope.fill" : "doc.text.fill")
                            .tag(k)
                    }
                }
                .pickerStyle(.segmented)

                inputCard
                detailsCard

                Button {
                    save()
                } label: {
                    Label("Ablegen", systemImage: "tray.and.arrow.down.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Auto-Ablage")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Abbrechen") { dismiss() }
            }
        }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Einfügen")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Spacer()
                Text(kind == .mail ? "E-Mail hier einfügen" : "Dokumenttext hier einfügen")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $rawText)
                    .frame(minHeight: 130)
                    .scrollContentBackground(.hidden)
                if rawText.isEmpty {
                    Text(kind == .mail
                         ? "Komplette E-Mail einfügen – Von, An, Betreff und Text werden automatisch erkannt …"
                         : "Text des Dokuments einfügen – Titel und Kategorie werden automatisch erkannt …")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .padding(.horizontal, 6)
                        .allowsHitTesting(false)
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.tertiarySystemGroupedBackground))
            )
            .onChange(of: rawText) { _ in
                runAutoFiling(overwrite: false)
            }

            Button {
                runAutoFiling(overwrite: true)
            } label: {
                Label("Automatisch einordnen", systemImage: "wand.and.stars")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .disabled(rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Details")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            if kind == .mail {
                fieldRow(icon: "person.fill", text: $sender, placeholder: "Von (Absender)")
                fieldRow(icon: "person.2.fill", text: $recipient, placeholder: "An (Empfänger)")
                fieldRow(icon: "text.quote", text: $subject, placeholder: "Betreff")
                HStack(spacing: 10) {
                    Image(systemName: "calendar")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.tint)
                        .frame(width: 22)
                    DatePicker("Datum", selection: $mailDate, displayedComponents: [.date, .hourAndMinute])
                }
            } else {
                fieldRow(icon: "text.justify.leading", text: $title, placeholder: "Titel")
            }

            HStack(spacing: 10) {
                Image(systemName: category.icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(category.color)
                    .frame(width: 22)
                Picker("Kategorie", selection: $category) {
                    ForEach(allCategories, id: \.self) { c in
                        Label(c.name, systemImage: c.icon).tag(c)
                    }
                }
            }

            fieldRow(icon: "tag", text: $tagsText, placeholder: "Schlagwörter (Komma-getrennt)")

            HStack(spacing: 10) {
                Image(systemName: "clock")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 22)
                Toggle("Fälligkeit", isOn: $hasDueDate.animation())
            }
            if hasDueDate {
                DatePicker("Fällig am", selection: $dueDate, displayedComponents: .date)
                    .padding(.leading, 32)
            }

            Divider()

            ZStack(alignment: .topLeading) {
                TextEditor(text: $content)
                    .frame(minHeight: 120)
                    .scrollContentBackground(.hidden)
                if content.isEmpty {
                    Text("Inhalt …")
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .allowsHitTesting(false)
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.tertiarySystemGroupedBackground))
            )

            if kind == .mail {
                Label("Die E-Mail wird beim Ablegen automatisch als PDF gespeichert und dem Dokument angehängt.",
                      systemImage: "doc.richtext")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func fieldRow(icon: String, text: Binding<String>, placeholder: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.tint)
                .frame(width: 22)
            TextField(placeholder, text: text)
        }
    }

    // MARK: - Erfolg

    private func successView(_ title: String) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.green)
            Text("Abgelegt")
                .font(.title2.weight(.bold))
            Text("„\(title)“ wurde in der Ablage gespeichert" + (kind == .mail ? " – die E-Mail liegt als PDF bei." : "."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
            VStack(spacing: 10) {
                Button {
                    resetForm()
                } label: {
                    Label("Weiteres Element ablegen", systemImage: "plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                Button("Fertig") { dismiss() }
                    .font(.subheadline.weight(.semibold))
            }
        }
        .padding(24)
    }

    private func resetForm() {
        rawText = ""
        title = ""
        sender = ""
        recipient = ""
        subject = ""
        mailDate = Date()
        content = ""
        category = .builtIn(.sonstiges)
        tagsText = ""
        hasDueDate = false
        dueDate = Date().addingTimeInterval(7 * 86400)
        hasParsedBefore = false
        savedTitle = nil
    }

    // MARK: - Automatische Einordnung

    private var autoTags: [String] {
        var tags: [String] = []
        if kind == .mail { tags.append("e-mail") }
        let haystack = rawText.lowercased()
        if haystack.contains("dringend") { tags.append("dringend") }
        if haystack.contains("wichtig") { tags.append("wichtig") }
        return tags
    }

    private func runAutoFiling(overwrite: Bool) {
        let text = rawText
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        var parsedSender = ""
        var parsedRecipient = ""
        var parsedSubject = ""
        var parsedDate: Date?
        var bodyLines: [String] = []
        var foundHeader = false

        let dateFormatters: [DateFormatter] = ["d.M.yyyy, HH:mm", "d.M.yyyy HH:mm", "d.M.yyyy"].map { format in
            let f = DateFormatter()
            f.locale = Locale(identifier: "de_DE")
            f.dateFormat = format
            return f
        }

        for rawLine in text.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            let lower = line.lowercased()

            func value(after prefixes: [String]) -> String? {
                for prefix in prefixes where lower.hasPrefix(prefix) {
                    let rest = line.dropFirst(prefix.count)
                        .trimmingCharacters(in: CharacterSet(charactersIn: ": \t"))
                    if !rest.isEmpty { return rest }
                }
                return nil
            }

            if let v = value(after: ["von:", "from:"]) {
                parsedSender = v
                foundHeader = true
                continue
            }
            if let v = value(after: ["an:", "to:", "cc:"]) {
                parsedRecipient = parsedRecipient.isEmpty ? v : parsedRecipient + ", " + v
                foundHeader = true
                continue
            }
            if let v = value(after: ["betreff:", "subject:"]) {
                parsedSubject = v
                foundHeader = true
                continue
            }
            if let v = value(after: ["datum:", "date:", "gesendet:"]) {
                for formatter in dateFormatters where parsedDate == nil {
                    parsedDate = formatter.date(from: v)
                }
                foundHeader = true
                continue
            }
            bodyLines.append(rawLine)
        }

        let body = bodyLines
            .drop { $0.trimmingCharacters(in: .whitespaces).isEmpty }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if overwrite || sender.isEmpty { sender = parsedSender }
        if overwrite || recipient.isEmpty { recipient = parsedRecipient }
        if overwrite || subject.isEmpty { subject = parsedSubject }
        if let parsed = parsedDate, overwrite || !hasParsedBefore {
            mailDate = parsed
        }

        // Titel: Betreff, sonst erste Inhaltszeile.
        if overwrite || title.isEmpty {
            let firstLine = bodyLines
                .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }?
                .trimmingCharacters(in: .whitespaces) ?? ""
            title = parsedSubject.isEmpty
                ? String(firstLine.prefix(60))
                : parsedSubject
        }

        if overwrite || content.isEmpty {
            content = body.isEmpty && kind == .mail && foundHeader ? text : body
        }

        // Kategorie automatisch erkennen.
        if overwrite || category == .builtIn(.sonstiges) {
            category = detectCategory(in: text)
        }

        // Fälligkeit automatisch erkennen ("fällig am 12.11.2026").
        if let due = detectDueDate(in: text), overwrite || !hasDueDate {
            hasDueDate = true
            dueDate = due
        }

        // Schlagwörter ergänzen.
        let existing = tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        let additions = autoTags.filter { !existing.contains($0.lowercased()) }
        if overwrite {
            tagsText = autoTags.joined(separator: ", ")
        } else if !additions.isEmpty {
            tagsText = tagsText.isEmpty ? additions.joined(separator: ", ")
                : tagsText + ", " + additions.joined(separator: ", ")
        }

        hasParsedBefore = true
    }

    private func detectCategory(in text: String) -> DocCategory {
        let haystack = text.lowercased()
        for candidate in allCategories {
            let name = candidate.name.lowercased().trimmingCharacters(in: .whitespaces)
            guard name.count >= 4 else { continue }
            // Plural-Stamm: "Rechnungen" → "rechnung", "Verträge" → "vertrag".
            var stem = name
            if stem.hasSuffix("en") {
                stem = String(stem.dropLast(2))
            } else if stem.hasSuffix("n") {
                stem = String(stem.dropLast(1))
            }
            if haystack.contains(stem) { return candidate }
        }
        return .builtIn(.sonstiges)
    }

    private func detectDueDate(in text: String) -> Date? {
        guard let match = text.firstMatch(of: /f[äa]llig(?:keit)?\s*(?:am|zum|bis|bis zum)?\s*(\d{1,2})\.(\d{1,2})\.(\d{2,4})/) else {
            return nil
        }
        guard let d = Int(match.output.1), let m = Int(match.output.2) else { return nil }
        var y = Int(match.output.3) ?? 0
        if y < 100 { y += 2000 }
        var components = DateComponents()
        components.day = d
        components.month = m
        components.year = y
        return Calendar.current.date(from: components)
    }

    // MARK: - Sichern

    private func save() {
        let tags = tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        let now = Date()
        let finalTitle = title.trimmingCharacters(in: .whitespaces)
        let finalContent = content.isEmpty
            ? rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            : content

        let doc = OfficeDocument(
            title: finalTitle.isEmpty ? (kind == .mail ? "E-Mail" : "Dokument") : finalTitle,
            documentContent: finalContent,
            categoryRaw: Category.sonstiges.rawValue,
            statusRaw: DocStatus.neu.rawValue,
            tags: tags,
            dueDate: hasDueDate ? dueDate : nil,
            createdAt: now,
            updatedAt: now
        )
        switch category {
        case .builtIn(let c):
            doc.categoryRaw = c.rawValue
        case .custom(let c):
            doc.categoryRef = c
        }
        modelContext.insert(doc)

        // E-Mails werden als PDF gespeichert und angehängt.
        if kind == .mail,
           let pdfData = MailPDFComposer.makeMailPDF(sender: sender,
                                                     recipient: recipient,
                                                     sentAt: mailDate,
                                                     subject: subject,
                                                     body: finalContent) {
            let mailAttachment = DocumentAttachment(document: doc, pdfData: pdfData)
            mailAttachment.orderIndex = doc.attachmentList.count
            modelContext.insert(mailAttachment)
        }

        try? modelContext.save()
        savedTitle = doc.title
    }
}
