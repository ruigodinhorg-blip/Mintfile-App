//
//  LettersView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData
import UIKit

// MARK: - Briefübersicht

struct LettersView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Letter.updatedAt, order: .reverse)
    private var letters: [Letter]

    @State private var showingNew = false
    @State private var editingLetter: Letter?
    @State private var shareItem: ShareItem?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if letters.isEmpty {
                    emptyState
                } else {
                    ForEach(letters) { letter in
                        Button {
                            editingLetter = letter
                        } label: {
                            letterRow(letter)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                delete(letter)
                            } label: {
                                Label("Löschen", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Briefe")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                NavigationLink {
                    MailMergeView()
                } label: {
                    Label("Serienbrief", systemImage: "envelope.stack")
                }

                NavigationLink {
                    LetterTemplatesView()
                } label: {
                    Label("Briefvorlagen", systemImage: "square.on.square")
                }

                NavigationLink {
                    AddressBookView()
                } label: {
                    Label("Adressbuch", systemImage: "person.crop.circle")
                }

                Button {
                    showingNew = true
                } label: {
                    Label("Neuer Brief", systemImage: "plus.circle.fill")
                }
            }
        }
        .sheet(isPresented: $showingNew) {
            LetterEditorView()
        }
        .sheet(item: $editingLetter) { letter in
            LetterEditorView(letter: letter)
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
    }

    // MARK: - Zeilen & Zustände

    private func letterRow(_ letter: Letter) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "envelope.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Color.accentColor))

            VStack(alignment: .leading, spacing: 3) {
                Text(letter.displayTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(letter.recipientAddress
                        .split(separator: "\n", omittingEmptySubsequences: true)
                        .first.map(String.init) ?? "Kein Empfänger")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text(letter.updatedAt, format: .dateTime.day().month().year())
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if let postage = letter.postage {
                    Text(postage.rawValue)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "envelope")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tertiary)
            Text("Noch keine Briefe")
                .font(.headline)
            Text("Lege einen Brief an, gib Empfänger und Text ein und drucke ihn in DIN A4 – inklusive Porto-Feld.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                showingNew = true
            } label: {
                Label("Brief anlegen", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.vertical, 48)
        .frame(maxWidth: .infinity)
    }

    private func delete(_ letter: Letter) {
        modelContext.delete(letter)
        try? modelContext.save()
    }
}

// MARK: - Brief-Editor

struct LetterEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// Vorhandener Brief zum Bearbeiten; nil = neuer Brief.
    var letter: Letter?

    @State private var senderName = ""
    @State private var senderAddress = ""
    @State private var recipientAddress = ""
    @State private var subject = ""
    @State private var bodyText = ""
    @State private var postage: PostageFormat?
    @State private var shareItem: ShareItem?
    @State private var showingContactPicker = false
    @State private var showingTemplatePicker = false

    @Query(sort: \LetterTemplate.updatedAt, order: .reverse)
    private var templates: [LetterTemplate]

    private var isReady: Bool {
        !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Absender") {
                    TextField("Name", text: $senderName)
                    TextField("Straße Hausnummer, PLZ Ort", text: $senderAddress, axis: .vertical)
                        .lineLimit(1 ... 3)
                }
                Section("Empfänger") {
                    Button {
                        showingContactPicker = true
                    } label: {
                        Label("Empfänger aus Adressbuch wählen", systemImage: "person.crop.circle")
                    }

                    TextField("Name\nStraße Hausnummer\nPLZ Ort", text: $recipientAddress, axis: .vertical)
                        .lineLimit(1 ... 6)
                }
                Section {
                    Button {
                        showingTemplatePicker = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "square.on.square")
                                .foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Aus Briefvorlage einfügen")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                                Text(templates.isEmpty
                                     ? "Vorlagen im Briefvorlagen-Bereich anlegen"
                                     : "\(templates.count) Vorlagen verfügbar")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }

                    TextField("Betreff", text: $subject)
                    TextField("Dein Brieftext …", text: $bodyText, axis: .vertical)
                        .lineLimit(8 ... 16)
                } header: {
                    Text("Brief")
                } footer: {
                    Text("Eine Vorlage füllt Betreff, Brieftext und Porto vor – der Empfänger bleibt frei.")
                }
                Section {
                    Picker("Porto aufdrucken", selection: $postage) {
                        Text("Kein Porto-Feld").tag(PostageFormat?.none)
                        ForEach(PostageFormat.allCases) { format in
                            Text("\(format.rawValue) · \(format.price)")
                                .tag(PostageFormat?.some(format))
                        }
                    }
                    if let postage {
                        Text("\(postage.info). Das Porto-Feld wird im Anschriftenfeld oben rechts gedruckt – rechtsbündig am rechten Rand, Oberkante 45 mm von der Blattoberkante, so wie es die Frankiervorgabe der Deutschen Post verlangt. Die Briefmarke mit Wertangabe wird dort aufgeklebt.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text(PostageFormat.normNote)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    // Direkte Verbindung zum e-Porto der Deutschen Post:
                    // Internetmarke dort kaufen und auf das Porto-Feld drucken.
                    Link(destination: URL(string: "https://www.eporto.de")!) {
                        HStack(spacing: 10) {
                            Image(systemName: "arrow.up.forward.square")
                                .foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Internetmarke bei e-Porto kaufen")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                                Text("Offizielles Porto-Portal der Deutschen Post")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                } header: {
                    Text("Porto")
                } footer: {
                    Text("Das Porto-Feld (74 × 30 mm) sitzt in der Frankierzone im Anschriftenfeld oben rechts – exakt nach Vorgabe der Deutschen Post (DIN 5008). Die Internetmarke von e-Porto trägt bereits die Wertangabe und darf direkt aufgedruckt werden.")
                }
            }
            .navigationTitle(letter == nil ? "Neuer Brief" : "Brief bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        printLetter()
                    } label: {
                        Label("Drucken", systemImage: "printer")
                    }
                    .disabled(!isReady)

                    Button {
                        shareLetter()
                    } label: {
                        Label("Als PDF teilen", systemImage: "square.and.arrow.up")
                    }
                    .disabled(!isReady)

                    Button("Speichern") {
                        save()
                    }
                }
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
            }
            .sheet(isPresented: $showingContactPicker) {
                ContactPickerView { contact in
                    recipientAddress = contact.letterAddress
                }
            }
            .sheet(isPresented: $showingTemplatePicker) {
                TemplatePickerSheet(
                    onPick: { applyTemplate($0) },
                    onCancel: { showingTemplatePicker = false }
                )
                .presentationDetents([.medium, .large])
            }
            .onAppear(perform: load)
        }
    }

    // MARK: - Logik

    /// Übernimmt Betreff, Brieftext und Porto-Vorauswahl aus der gewählten
    /// Vorlage. Der Empfänger bleibt frei und wird separat gewählt.
    private func applyTemplate(_ template: LetterTemplate) {
        subject = template.subject
        bodyText = template.templateBody
        postage = template.postage
        showingTemplatePicker = false
    }

    private func load() {
        guard let letter else { return }
        senderName = letter.senderName
        senderAddress = letter.senderAddress
        recipientAddress = letter.recipientAddress
        subject = letter.subject
        bodyText = letter.body
        postage = letter.postage
    }

    private func makePDF() -> URL? {
        LetterPDFComposer.makePDF(
            senderName: senderName,
            senderAddress: senderAddress,
            recipientAddress: recipientAddress,
            subject: subject,
            body: bodyText,
            postage: postage,
            letterDate: letter?.createdAt ?? Date()
        )
    }

    private func printLetter() {
        guard isReady, let url = makePDF() else { return }
        LetterPDFComposer.printPDF(at: url, jobName: subject.isEmpty ? "Brief" : subject)
    }

    private func shareLetter() {
        guard isReady, let url = makePDF() else { return }
        shareItem = ShareItem(url: url)
    }

    private func save() {
        let now = Date()
        if let letter {
            letter.senderName = senderName
            letter.senderAddress = senderAddress
            letter.recipientAddress = recipientAddress
            letter.subject = subject
            letter.body = bodyText
            letter.postage = postage
            letter.updatedAt = now
        } else {
            let newLetter = Letter(
                senderName: senderName,
                senderAddress: senderAddress,
                recipientAddress: recipientAddress,
                subject: subject,
                body: bodyText,
                postageFormat: postage?.rawValue,
                createdAt: now,
                updatedAt: now
            )
            modelContext.insert(newLetter)
        }
        try? modelContext.save()
        dismiss()
    }
}


// MARK: - Vorlagen-Auswahl im Brief-Editor

/// Sheet zur Auswahl einer Briefvorlage im Brief-Editor. Tippen auf eine
/// Vorlage füllt Betreff, Brieftext und Porto vor; der Empfänger bleibt frei.
struct TemplatePickerSheet: View {
    @Query(sort: \LetterTemplate.updatedAt, order: .reverse)
    private var templates: [LetterTemplate]

    var onPick: (LetterTemplate) -> Void
    var onCancel: () -> Void

    var body: some View {
        NavigationStack {
            Group {
                if templates.isEmpty {
                    ContentUnavailableView(
                        "Noch keine Briefvorlagen",
                        systemImage: "envelope",
                        description: Text("Lege im Briefvorlagen-Bereich eine Vorlage mit Betreff, Brieftext und Porto an.")
                    )
                } else {
                    List {
                        ForEach(templates) { template in
                            Button {
                                onPick(template)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "envelope.fill")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 34, height: 34)
                                        .background(Circle().fill(Color.accentColor))

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(template.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text(template.preview.isEmpty ? template.subject : template.preview)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }

                                    Spacer(minLength: 8)

                                    if let postage = template.postage {
                                        Text(postage.rawValue)
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Vorlage wählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", action: onCancel)
                }
            }
        }
    }
}
