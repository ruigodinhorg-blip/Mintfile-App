//
//  AddressBookView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData

// MARK: - Adressbuch

struct AddressBookView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LetterContact.name, order: .forward)
    private var contacts: [LetterContact]

    @State private var searchText = ""
    @State private var showingNewContact = false
    @State private var editingContact: LetterContact?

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
            ToolbarItem(placement: .topBarTrailing) {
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
