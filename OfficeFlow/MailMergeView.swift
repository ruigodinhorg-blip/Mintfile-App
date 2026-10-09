//
//  MailMergeView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData
import UIKit

// MARK: - Serienbriefe (Seriendruck)

/// Seriendruck: Empfänger per Mehrfachauswahl aus dem Adressbuch wählen,
/// Brieftext mit Platzhaltern personalisieren und pro Empfänger ein
/// DIN-A4-PDF mit richtigem Adressblock erzeugen – als Stapel teilbar
/// oder direkt in die Druckwarteschlange.
struct MailMergeView: View {
    @Query(sort: \LetterContact.name)
    private var contacts: [LetterContact]

    @State private var searchText = ""
    @State private var selected = Set<PersistentIdentifier>()
    @State private var showingCompose = false

    private var filtered: [LetterContact] {
        guard !searchText.isEmpty else { return contacts }
        return contacts.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || $0.addressLine.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var selectedContacts: [LetterContact] {
        contacts.filter { selected.contains($0.persistentModelID) }
    }

    private var allSelected: Bool {
        !filtered.isEmpty && filtered.allSatisfy { selected.contains($0.persistentModelID) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Empfänger aus dem Adressbuch auswählen")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if contacts.isEmpty {
                    emptyContacts
                } else if filtered.isEmpty {
                    noMatches
                } else {
                    selectAllCard
                    contactCard
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Seriendruck")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $searchText, prompt: "Kontakte durchsuchen")
        .safeAreaInset(edge: .bottom) {
            if !contacts.isEmpty {
                bottomBar
            }
        }
    }

    // MARK: - Auswahl-Liste

    private var selectAllCard: some View {
        Button {
            withAnimation(.snappy) { toggleAll() }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: allSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24))
                    .foregroundStyle(allSelected ? Color.accentColor : Color(.tertiaryLabel))

                Text("Alle auswählen")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
        }
        .buttonStyle(.plain)
    }

    private var contactCard: some View {
        VStack(spacing: 0) {
            ForEach(filtered) { contact in
                contactRow(contact)
                if contact != filtered.last {
                    Divider()
                        .padding(.leading, 66)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private func contactRow(_ contact: LetterContact) -> some View {
        let isSelected = selected.contains(contact.persistentModelID)
        return Button {
            withAnimation(.snappy) { toggle(contact) }
        } label: {
            HStack(spacing: 12) {
                Text(contact.initials)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.accentColor))

                VStack(alignment: .leading, spacing: 3) {
                    Text(contact.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(contact.addressLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24))
                    .foregroundStyle(isSelected ? Color.accentColor : Color(.tertiaryLabel))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(isSelected ? Color.accentColor.opacity(0.12) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var emptyContacts: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tertiary)
            Text("Adressbuch ist leer")
                .font(.headline)
            Text("Lege zuerst Empfänger im Adressbuch an, um einen Serienbrief zu schreiben.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 48)
        .frame(maxWidth: .infinity)
    }

    private var noMatches: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tertiary)
            Text("Keine Treffer")
                .font(.headline)
            Text("Passe die Suche an.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 48)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Untere Leiste

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Text(selectionLabel)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()

            Spacer(minLength: 8)

            NavigationLink {
                MailMergeComposeView(recipients: selectedContacts)
            } label: {
                Text("Brieftext anpassen")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Color.accentColor))
                    .foregroundStyle(.white)
            }
            .disabled(selected.isEmpty)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .padding(.horizontal)
        .padding(.vertical, 6)
    }

    private var selectionLabel: String {
        let count = selected.count
        return count == 1 ? "1 Empfänger ausgewählt" : "\(count) Empfänger ausgewählt"
    }

    // MARK: - Logik

    private func toggle(_ contact: LetterContact) {
        let id = contact.persistentModelID
        if selected.contains(id) {
            selected.remove(id)
        } else {
            selected.insert(id)
        }
    }

    private func toggleAll() {
        if allSelected {
            for contact in filtered {
                selected.remove(contact.persistentModelID)
            }
        } else {
            for contact in filtered {
                selected.insert(contact.persistentModelID)
            }
        }
    }
}

// MARK: - Brieftext anpassen (Schritt 2)

/// Zweiter Seriendruck-Schritt: Betreff und Brieftext mit den Platzhaltern
/// {Name} und {Anrede} verfassen. Für jeden Empfänger entsteht ein eigenes
/// DIN-A4-PDF mit seinem Adressblock – als Stapel teilbar oder druckbar.
struct MailMergeComposeView: View {
    var recipients: [LetterContact]

    @State private var senderName = ""
    @State private var senderAddress = ""
    @State private var subject = ""
    @State private var bodyText = ""
    @State private var postage: PostageFormat?
    @State private var isGenerating = false
    @State private var shareURLs: [URL] = []
    @State private var showingShare = false
    @State private var generationFailed = false

    private var isReady: Bool {
        !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !recipients.isEmpty
    }

    var body: some View {
        Form {
            Section("Absender") {
                TextField("Name", text: $senderName)
                TextField("Straße Hausnummer, PLZ Ort", text: $senderAddress, axis: .vertical)
                    .lineLimit(1 ... 3)
            }
            Section {
                TextField("Betreff", text: $subject)
                TextField("Dein Brieftext …", text: $bodyText, axis: .vertical)
                    .lineLimit(8 ... 16)

                HStack(spacing: 8) {
                    placeholderButton("{Name}")
                    placeholderButton("{Anrede}")
                    Spacer()
                    Text("\(recipients.count) Empfänger")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.accentColor)
                }
            } header: {
                Text("Brief")
            } footer: {
                Text("{Name} wird durch den Empfängernamen ersetzt. {Anrede} wird automatisch persönlich: Steht Frau oder Herr im Namen, wird Sehr geehrte Frau beziehungsweise Sehr geehrter Herr mit dem Nachnamen eingefügt, sonst Sehr geehrte Damen und Herren. Jeder Empfänger erhält sein eigenes DIN-A4-PDF mit seinem Adressblock.")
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
                    Text("\(postage.info). Das Porto-Feld wird im Anschriftenfeld oben rechts auf jedes Brief-PDF gedruckt.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Porto")
            }
        }
        .navigationTitle("Brieftext anpassen")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            actionBar
        }
        .sheet(isPresented: $showingShare) {
            ShareSheet(items: shareURLs)
        }
        .alert("PDF-Erzeugung fehlgeschlagen",
               isPresented: $generationFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Die Briefe konnten nicht als PDF erzeugt werden. Bitte erneut versuchen.")
        }
        .onAppear(perform: load)
    }

    // MARK: - Aktionen

    private var actionBar: some View {
        HStack(spacing: 10) {
            Button {
                generatePDFs { urls in
                    guard !urls.isEmpty else { return }
                    printStack(urls)
                }
            } label: {
                Label("Drucken", systemImage: "printer")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.bordered)
            .tint(.accentColor)
            .disabled(!isReady || isGenerating)

            Button {
                generatePDFs { urls in
                    guard !urls.isEmpty else { return }
                    shareURLs = urls
                    showingShare = true
                }
            } label: {
                if isGenerating {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else {
                    Label("PDF-Stapel teilen", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.accentColor)
            .disabled(!isReady || isGenerating)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func placeholderButton(_ placeholder: String) -> some View {
        Button {
            bodyText += (bodyText.isEmpty ? "" : " ") + placeholder
        } label: {
            Text(placeholder)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                .foregroundStyle(Color.accentColor)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Logik

    private func load() {
        let defaults = UserDefaults.standard
        senderName = defaults.string(forKey: "mailmerge.senderName") ?? ""
        senderAddress = defaults.string(forKey: "mailmerge.senderAddress") ?? ""
    }

    private func saveSender() {
        let defaults = UserDefaults.standard
        defaults.set(senderName, forKey: "mailmerge.senderName")
        defaults.set(senderAddress, forKey: "mailmerge.senderAddress")
    }

    /// Erzeugt für jeden Empfänger ein personalisiertes DIN-A4-PDF.
    private func generatePDFs(completion: @escaping ([URL]) -> Void) {
        guard isReady, !isGenerating else { return }
        isGenerating = true
        saveSender()

        let senderName = senderName
        let senderAddress = senderAddress
        let subject = subject
        let bodyText = bodyText
        let postage = postage
        let recipients = recipients
        let letterDate = Date()

        Task.detached(priority: .userInitiated) {
            let urls: [URL] = await withTaskGroup(of: URL?.self) { group in
                for contact in recipients {
                    group.addTask {
                        let personalizedSubject = MailMerge.personalize(subject, for: contact)
                        let personalizedBody = MailMerge.personalize(bodyText, for: contact)
                        return LetterPDFComposer.makePDF(
                            senderName: senderName,
                            senderAddress: senderAddress,
                            recipientAddress: contact.letterAddress,
                            subject: personalizedSubject,
                            body: personalizedBody,
                            postage: postage,
                            letterDate: letterDate
                        )
                    }
                }
                var collected: [URL] = []
                for await url in group {
                    if let url { collected.append(url) }
                }
                return collected
            }

            await MainActor.run {
                isGenerating = false
                if urls.isEmpty {
                    generationFailed = true
                } else {
                    completion(urls)
                }
            }
        }
    }

    /// Legt den kompletten Stapel in die Druckwarteschlange.
    @MainActor
    private func printStack(_ urls: [URL]) {
        let printInfo = UIPrintInfo()
        printInfo.outputType = .general
        printInfo.jobName = subject.isEmpty ? "Serienbrief" : subject

        let controller = UIPrintInteractionController.shared
        controller.printInfo = printInfo
        controller.printingItems = urls
        controller.present(animated: true)
    }
}

// MARK: - Platzhalter-Personalisierung

enum MailMerge {

    /// Passt eine persönliche Anrede anhand des Namens an: Steht „Frau" oder
    /// „Herr" im Namen, wird der Nachname (letztes Wort) für die Anrede
    /// verwendet – sonst die neutrale Geschäftsanrede.
    static func salutation(for name: String) -> String {
        let words = name.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        let lowered = words.map { $0.lowercased() }

        if let index = lowered.firstIndex(of: "frau"), index + 1 < words.count {
            return "Sehr geehrte Frau \(lastName(of: words, from: index + 1))"
        }
        if let index = lowered.firstIndex(where: { $0 == "herr" || $0 == "herrn" }),
           index + 1 < words.count {
            return "Sehr geehrter Herr \(lastName(of: words, from: index + 1))"
        }
        return "Sehr geehrte Damen und Herren"
    }

    private static func lastName(of words: [String], from index: Int) -> String {
        words[index...].joined(separator: " ")
    }

    /// Ersetzt {Name} und {Anrede} in Betreff und Brieftext.
    static func personalize(_ text: String, for contact: LetterContact) -> String {
        text
            .replacingOccurrences(of: "{Name}", with: contact.name)
            .replacingOccurrences(of: "{Anrede}", with: salutation(for: contact.name))
    }
}
