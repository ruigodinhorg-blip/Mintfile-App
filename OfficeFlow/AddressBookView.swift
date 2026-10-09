//
//  AddressBookView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData
import Contacts

// MARK: - Adressbuch

struct AddressBookView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LetterContact.name, order: .forward)
    private var contacts: [LetterContact]

    @State private var searchText = ""
    @State private var showingNewContact = false
    @State private var editingContact: LetterContact?
    @State private var showingICloudImport = false

    private var filteredContacts: [LetterContact] {
        guard !searchText.isEmpty else { return contacts }
        return contacts.filter { contact in
            contact.name.localizedCaseInsensitiveContains(searchText)
                || contact.addressLine.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                header

                searchBar

                if contacts.isEmpty {
                    emptyState
                } else if filteredContacts.isEmpty {
                    noResults
                } else {
                    contactList
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showingICloudImport = true
                } label: {
                    Image(systemName: "person.crop.rectangle.stack")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.accentColor.opacity(0.14)))
                }
                .accessibilityLabel("Kontakte aus iCloud importieren")

                Button {
                    showingNewContact = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.accentColor.opacity(0.14)))
                }
                .accessibilityLabel("Neuer Kontakt")
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                showingNewContact = true
            } label: {
                Label("Neuer Kontakt", systemImage: "plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
        .sheet(isPresented: $showingNewContact) {
            ContactFormView()
        }
        .sheet(item: $editingContact) { contact in
            ContactFormView(contact: contact)
        }
        .sheet(isPresented: $showingICloudImport) {
            ICloudImportView()
        }
    }

    // MARK: - Bereiche

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                Text("Adressbuch")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.primary)
                Spacer()
            }
            Text("Empfänger für deine Briefe")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
            TextField("Kontakt suchen", text: $searchText)
                .font(.body)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var contactList: some View {
        VStack(spacing: 0) {
            ForEach(filteredContacts) { contact in
                Button {
                    editingContact = contact
                } label: {
                    contactRow(contact)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button(role: .destructive) {
                        delete(contact)
                    } label: {
                        Label("Löschen", systemImage: "trash")
                    }
                }

                if contact != filteredContacts.last {
                    Divider()
                        .padding(.leading, 66)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func contactRow(_ contact: LetterContact) -> some View {
        HStack(spacing: 14) {
            Text(contact.initials)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.accentColor))

            VStack(alignment: .leading, spacing: 3) {
                Text(contact.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(contact.addressLine.isEmpty ? "Keine Adresse" : contact.addressLine)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(.tertiaryLabel))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.crop.circle")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tertiary)
            Text("Noch keine Kontakte")
                .font(.headline)
            Text("Speichere Empfänger, um sie in deinen Briefen direkt auszuwählen.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                showingNewContact = true
            } label: {
                Label("Kontakt anlegen", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)

            Button {
                showingICloudImport = true
            } label: {
                Label("Aus iCloud importieren", systemImage: "person.crop.rectangle.stack")
                    .font(.subheadline.weight(.semibold))
            }
        }
        .padding(.vertical, 48)
        .frame(maxWidth: .infinity)
    }

    private var noResults: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 36, weight: .light))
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

    private func delete(_ contact: LetterContact) {
        modelContext.delete(contact)
        try? modelContext.save()
    }
}

// MARK: - Kontakt anlegen / bearbeiten

struct ContactFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// Vorhandener Kontakt zum Bearbeiten; nil = neuer Kontakt.
    var contact: LetterContact?

    @State private var name = ""
    @State private var street = ""
    @State private var postalCode = ""
    @State private var city = ""

    private var isReady: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Kontakt") {
                    TextField("Name", text: $name)
                }
                Section("Adresse") {
                    TextField("Straße und Hausnummer", text: $street)
                    TextField("PLZ", text: $postalCode)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("Ort", text: $city)
                }
            }
            .navigationTitle(contact == nil ? "Neuer Kontakt" : "Kontakt bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Speichern") { save() }
                        .disabled(!isReady)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard let contact else { return }
        name = contact.name
        street = contact.street
        postalCode = contact.postalCode
        city = contact.city
    }

    private func save() {
        if let contact {
            contact.name = name
            contact.street = street
            contact.postalCode = postalCode
            contact.city = city
        } else {
            modelContext.insert(LetterContact(
                name: name,
                street: street,
                postalCode: postalCode,
                city: city
            ))
        }
        try? modelContext.save()
        dismiss()
    }
}

// MARK: - Empfänger-Auswahl im Brief-Editor

struct ContactPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \LetterContact.name, order: .forward)
    private var contacts: [LetterContact]

    @State private var searchText = ""

    /// Wird mit dem gewählten Kontakt aufgerufen.
    let onSelect: (LetterContact) -> Void

    private var filteredContacts: [LetterContact] {
        guard !searchText.isEmpty else { return contacts }
        return contacts.filter { contact in
            contact.name.localizedCaseInsensitiveContains(searchText)
                || contact.addressLine.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if contacts.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 44, weight: .light))
                            .foregroundStyle(.tertiary)
                        Text("Noch keine Kontakte")
                            .font(.headline)
                        Text("Lege zuerst Kontakte im Adressbuch an.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(filteredContacts) { contact in
                            Button {
                                onSelect(contact)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(contact.name)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(contact.addressLine)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            .tint(.primary)
                        }
                    }
                    .searchable(text: $searchText, prompt: "Kontakt suchen")
                }
            }
            .navigationTitle("Empfänger wählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
            }
        }
    }
}


// MARK: - iCloud-Kontakte importieren

/// Importiert Empfänger aus der mit iCloud synchronisierten Kontakte-App
/// des Geräts. Angeboten werden Kontakte mit Postanschrift; Kontakte, die
/// bereits im Adressbuch stehen (gleicher Name), werden übersprungen.
struct ICloudImportView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \LetterContact.name, order: .forward)
    private var existingContacts: [LetterContact]

    private enum AccessState { case requesting, granted, denied }
    @State private var accessState: AccessState = .requesting
    @State private var systemContacts: [CNContact] = []
    @State private var selected = Set<String>()
    @State private var importedCount = 0
    @State private var didFinish = false

    private let store = CNContactStore()

    // MARK: Helfer

    private func normalizedName(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .localizedLowercase
    }

    private func displayName(_ contact: CNContact) -> String {
        let formatted = CNContactFormatter.string(from: contact, style: .fullName)
        if let formatted, !formatted.isEmpty { return formatted }
        let organization = contact.organizationName
        return organization.isEmpty ? "Unbenannter Kontakt" : organization
    }

    private func postalAddress(_ contact: CNContact) -> CNPostalAddress? {
        contact.postalAddresses
            .compactMap { $0.value as CNPostalAddress? }
            .first { !$0.city.isEmpty || !$0.street.isEmpty }
    }

    private var existingNames: Set<String> {
        Set(existingContacts.map { normalizedName($0.name) })
    }

    /// Nur Kontakte anbieten, die es noch nicht im Adressbuch gibt.
    private var importable: [CNContact] {
        systemContacts.filter { !existingNames.contains(normalizedName(displayName($0))) }
    }

    // MARK: Laden

    private func loadContacts() {
        let keys: [CNKeyDescriptor] = [
            CNContactNamePrefixKey as CNKeyDescriptor,
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactMiddleNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor,
            CNContactOrganizationNameKey as CNKeyDescriptor,
            CNContactPostalAddressesKey as CNKeyDescriptor
        ]

        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .authorized, .limited:
            accessState = .granted
            fetchContacts(keys)
        case .notDetermined:
            store.requestAccess(for: .contacts) { granted, _ in
                DispatchQueue.main.async {
                    if granted {
                        accessState = .granted
                        fetchContacts(keys)
                    } else {
                        accessState = .denied
                    }
                }
            }
        case .denied, .restricted:
            accessState = .denied
        @unknown default:
            accessState = .denied
        }
    }

    private func fetchContacts(_ keys: [CNKeyDescriptor]) {
        let request = CNContactFetchRequest(keysToFetch: keys)
        var found: [CNContact] = []
        try? store.enumerateContacts(with: request) { contact, _ in
            if postalAddress(contact) != nil {
                found.append(contact)
            }
        }
        found.sort { displayName($0).localizedCaseInsensitiveCompare(displayName($1)) == .orderedAscending }
        systemContacts = found
        selected = Set(importable.map(\.identifier))
    }

    // MARK: Import

    private func importSelected() {
        var count = 0
        for contact in importable where selected.contains(contact.identifier) {
            guard let address = postalAddress(contact) else { continue }
            modelContext.insert(LetterContact(
                name: displayName(contact),
                street: address.street,
                postalCode: address.postalCode,
                city: address.city
            ))
            count += 1
        }
        try? modelContext.save()
        importedCount = count
        didFinish = count > 0
    }

    // MARK: Oberfläche

    var body: some View {
        NavigationStack {
            Group {
                if accessState == .requesting {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Kontakte werden gelesen …")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else if accessState == .denied {
                    deniedState
                } else if systemContacts.isEmpty {
                    emptyState
                } else if didFinish {
                    doneState
                } else {
                    selectionList
                }
            }
            .navigationTitle("iCloud-Kontakte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Importieren") { importSelected() }
                        .disabled(selected.isEmpty)
                        .font(.body.weight(.semibold))
                }
            }
            .task { loadContacts() }
        }
    }

    private var deniedState: some View {
        VStack(spacing: 14) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tertiary)
            Text("Kein Zugriff auf Kontakte")
                .font(.headline)
            Text("Damit Empfänger aus deinen iCloud-Kontakten importiert werden können, erlaube den Zugriff in den iOS-Einstellungen.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Link("Einstellungen öffnen", destination: URL(string: UIApplication.openSettingsURLString)!)
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.crop.rectangle.stack")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tertiary)
            Text("Keine Kontakte mit Adresse")
                .font(.headline)
            Text("In deinen iCloud-Kontakten ist keine Postanschrift gespeichert. Empfänger lassen sich daher nicht importieren – leg sie stattdessen von Hand an.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var doneState: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Color.accentColor)
            Text(importedCount == 1 ? "1 Kontakt importiert"
                                    : "\(importedCount) Kontakte importiert")
                .font(.headline)
            Text("Die Empfänger stehen ab sofort im Adressbuch und beim Schreiben von Briefen bereit.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Fertig") { dismiss() }
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var selectionList: some View {
        List {
            Section {
                ForEach(importable, id: \.identifier) { contact in
                    let isSelected = selected.contains(contact.identifier)
                    Button {
                        if isSelected {
                            selected.remove(contact.identifier)
                        } else {
                            selected.insert(contact.identifier)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Text(initials(for: contact))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(Color.accentColor))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(displayName(contact))
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if let address = postalAddress(contact) {
                                    Text(addressLine(address))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }

                            Spacer()

                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 22))
                                .foregroundStyle(isSelected ? Color.accentColor : Color(.tertiaryLabel))
                        }
                    }
                    .tint(.primary)
                }
            } header: {
                Text("\(selected.count) von \(importable.count) ausgewählt")
            } footer: {
                let skipped = systemContacts.count - importable.count
                if skipped > 0 {
                    Text(skipped == 1 ? "1 Kontakt ist bereits im Adressbuch und wird übersprungen."
                                      : "\(skipped) Kontakte sind bereits im Adressbuch und werden übersprungen.")
                } else {
                    Text("Kontakte mit Postanschrift aus deinen iCloud-Kontakten.")
                }
            }
        }
    }

    private func initials(for contact: CNContact) -> String {
        var result = ""
        if let first = contact.givenName.first { result.append(first) }
        if let last = contact.familyName.first { result.append(last) }
        if result.isEmpty, let first = contact.organizationName.first { result.append(first) }
        return result.isEmpty ? "?" : result.uppercased()
    }

    private func addressLine(_ address: CNPostalAddress) -> String {
        var parts: [String] = []
        if !address.street.isEmpty { parts.append(address.street) }
        let place = [address.postalCode, address.city].filter { !$0.isEmpty }.joined(separator: " ")
        if !place.isEmpty { parts.append(place) }
        return parts.joined(separator: ", ")
    }
}
