//
//  PaymentPlanView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData

// MARK: - Währung

/// Einheitliche Euro-Darstellung und Eingabeparsing für Beträge im
/// Zahlungsplan: Anzeige als "1.234,56 €", Eingabe akzeptiert Komma,
/// Punkt und Tausenderpunkte.
enum CurrencyFormat {
    private static let formatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "de_DE")
        return formatter
    }()

    /// Betrag als deutsche Währungsangabe, z. B. "1.234,50 €".
    static func string(_ value: Double) -> String {
        formatter.string(from: NSNumber(value: value))
            ?? String(format: "%.2f €", value)
    }

    /// Betrag als Eingabetext mit Komma (ohne €), z. B. "1234,50".
    static func entryText(_ value: Double) -> String {
        guard value != 0 else { return "" }
        return String(format: "%.2f", value).replacingOccurrences(of: ".", with: ",")
    }

    /// Wandelt den getippten Text in einen Betrag um. Akzeptiert
    /// "1234,56", "1234.56", "1.234,56", "1,234.56" und Anhänge wie "€".
    /// Liefert nil, wenn sich kein Betrag erkennen lässt.
    static func parse(_ raw: String) -> Double? {
        var text = raw
            .replacingOccurrences(of: "€", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }

        let lastComma = text.lastIndex(of: ",")
        let lastDot = text.lastIndex(of: ".")

        if let comma = lastComma, let dot = lastDot {
            // Beide Trennzeichen vorhanden: das spätere ist das
            // Dezimaltrennzeichen, das andere ein Tausenderpunkt.
            if comma > dot {
                text = text.replacingOccurrences(of: ".", with: "")
                    .replacingOccurrences(of: ",", with: ".")
            } else {
                text = text.replacingOccurrences(of: ",", with: "")
            }
        } else if let comma = lastComma {
            // Nur Kommas: mehrere bedeuten Tausenderpunkte.
            if text.filter({ $0 == "," }).count > 1 {
                text = text.replacingOccurrences(of: ",", with: "")
            } else {
                text = text.replacingOccurrences(of: ",", with: ".")
            }
        } else if lastDot != nil {
            // Nur Punkte: mehrere bedeuten Tausenderpunkte.
            if text.filter({ $0 == "." }).count > 1 {
                text = text.replacingOccurrences(of: ".", with: "")
            }
        }

        guard let value = Double(text), value.isFinite, value >= 0 else { return nil }
        return value
    }
}

// MARK: - Zahlungsplan-Bildschirm

/// Zahlungsplan eines Dokuments: Budget, geplante Zahlungen und deren
/// Bezahlstatus. Beträge werden klar mit €-Einheit angezeigt und im
/// Editor mit sichtbarem €-Feld eingegeben.
struct PaymentPlanView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let document: OfficeDocument

    // Der Plan wird als lokale Kopie bearbeitet und nach jeder Änderung
    // zurückgeschrieben – so bleibt die codierte Datenstruktur konsistent.
    @State private var plan = PaymentPlan()
    @State private var editingEntry: PaymentPlanEntry?
    @State private var showingEntryEditor = false
    @State private var showingBudgetEditor = false

    private var progress: Double {
        plan.budget > 0 ? min(1, plan.paidTotal / plan.budget) : 0
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    budgetCard
                    paymentsCard
                }
                .padding()
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Zahlungsplan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fertig") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        editingEntry = nil
                        showingEntryEditor = true
                    } label: {
                        Label("Zahlung hinzufügen", systemImage: "plus.circle.fill")
                    }
                }
            }
            .sheet(isPresented: $showingEntryEditor) {
                PaymentEntryEditor(plan: $plan, entry: editingEntry) { save() }
            }
            .sheet(isPresented: $showingBudgetEditor) {
                BudgetEditor(plan: $plan) { save() }
            }
            .onAppear {
                plan = document.paymentPlan ?? PaymentPlan()
            }
        }
    }

    /// Speichert den Zahlungsplan am Dokument – synchronisiert über iCloud.
    private func save() {
        document.paymentPlan = plan
        document.updatedAt = Date()
        try? modelContext.save()
    }

    // MARK: Budget

    private var budgetCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Budget")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Spacer()
                Button {
                    showingBudgetEditor = true
                } label: {
                    Label(plan.budget > 0 ? "Anpassen" : "Festlegen", systemImage: "pencil")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                }
            }

            HStack(alignment: .firstTextBaseline) {
                Text(CurrencyFormat.string(plan.budget))
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(CurrencyFormat.string(plan.paidTotal)) bezahlt")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.mint)
                    Text("\(CurrencyFormat.string(plan.openTotal)) offen")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }

            if plan.budget > 0 {
                ProgressView(value: progress)
                    .tint(progress >= 1 ? Color.mint : Color.accentColor)
                HStack {
                    Text("\(Int((progress * 100).rounded())) % des Budgets bezahlt")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(plan.entries.filter { $0.isPaid }.count) von \(plan.entries.count) Zahlungen")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if plan.budget > 0, plan.plannedTotal > plan.budget {
                Label("Die geplanten Zahlungen liegen \(CurrencyFormat.string(plan.plannedTotal - plan.budget)) über dem Budget.",
                      systemImage: "exclamationmark.triangle")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.orange)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    // MARK: Zahlungen

    private var paymentsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Zahlungen")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                if !plan.entries.isEmpty {
                    Text("\(plan.entries.count)")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                        .foregroundStyle(.tint)
                }
                Spacer()
                Button {
                    editingEntry = nil
                    showingEntryEditor = true
                } label: {
                    Label("Hinzufügen", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                }
            }

            if plan.entries.isEmpty {
                Text("Noch keine Zahlungen. Lege geplante Zahlungen an – z. B. Anzahlung und Restbetrag.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(plan.entries) { entry in
                        entryRow(entry)
                        if entry.id != plan.entries.last?.id {
                            Divider()
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color(.tertiarySystemGroupedBackground))
                )
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func entryRow(_ entry: PaymentPlanEntry) -> some View {
        HStack(spacing: 12) {
            Button {
                if let index = plan.entries.firstIndex(where: { $0.id == entry.id }) {
                    plan.entries[index].isPaid.toggle()
                    save()
                }
            } label: {
                Image(systemName: entry.isPaid ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24))
                    .foregroundStyle(entry.isPaid ? Color.mint : Color(.tertiaryLabel))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title.isEmpty ? "Zahlung" : entry.title)
                    .font(.subheadline.weight(.semibold))
                    .strikethrough(entry.isPaid)
                    .foregroundStyle(entry.isPaid ? Color.secondary : Color.primary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    if let due = entry.dueDate {
                        Text("geplant für \(due.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text(entry.isPaid ? "Bezahlt" : "Offen")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill((entry.isPaid ? Color.mint : Color.orange).opacity(0.15)))
                        .foregroundStyle(entry.isPaid ? Color.mint : Color.orange)
                }

                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Text(CurrencyFormat.string(entry.amount))
                .font(.subheadline.weight(.semibold).monospacedDigit())
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .contentShape(Rectangle())
        .contextMenu {
            Button {
                editingEntry = entry
                showingEntryEditor = true
            } label: {
                Label("Bearbeiten", systemImage: "pencil")
            }
            Button(role: .destructive) {
                plan.entries.removeAll { $0.id == entry.id }
                save()
            } label: {
                Label("Löschen", systemImage: "trash")
            }
        }
    }
}

// MARK: - Zahlungs-Eintrag bearbeiten

/// Editor für eine geplante Zahlung: Bezeichnung, Betrag mit klar
/// sichtbarer €-Einheit direkt am Eingabefeld, geplantes Datum und Notiz.
struct PaymentEntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var plan: PaymentPlan
    let entry: PaymentPlanEntry?
    let onSave: () -> Void

    @State private var title = ""
    @State private var amountText = ""
    @State private var dueDate = Date()
    @State private var hasDueDate = false
    @State private var note = ""

    private var parsedAmount: Double? {
        CurrencyFormat.parse(amountText)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Zahlung") {
                    TextField("Bezeichnung, z. B. Anzahlung", text: $title)

                    // Betrag mit sichtbarer €-Einheit direkt am Eingabefeld.
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text("€")
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            TextField("0,00", text: $amountText)
                                .keyboardType(.decimalPad)
                                .font(.headline.monospacedDigit())
                        }
                        if let amount = parsedAmount {
                            Text("= \(CurrencyFormat.string(amount))")
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.tint)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(.tertiarySystemFill))
                    )
                }

                Section("Geplantes Datum") {
                    Toggle("Datum festlegen", isOn: $hasDueDate.animation(.snappy))
                    if hasDueDate {
                        DatePicker("Zahlung am", selection: $dueDate, displayedComponents: .date)
                    }
                }

                Section("Notiz") {
                    TextField("z. B. Kontoverbindung, Rechnungsnummer", text: $note, axis: .vertical)
                        .lineLimit(1...3)
                }
            }
            .navigationTitle(entry == nil ? "Zahlung hinzufügen" : "Zahlung bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        let amount = parsedAmount ?? 0
                        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)

                        if let entry,
                           let index = plan.entries.firstIndex(where: { $0.id == entry.id }) {
                            plan.entries[index].title = trimmed
                            plan.entries[index].amount = amount
                            plan.entries[index].dueDate = hasDueDate ? dueDate : nil
                            plan.entries[index].note = note
                        } else {
                            plan.entries.append(PaymentPlanEntry(
                                title: trimmed,
                                amount: amount,
                                dueDate: hasDueDate ? dueDate : nil,
                                note: note
                            ))
                        }
                        onSave()
                        dismiss()
                    }
                    .disabled(parsedAmount == nil)
                }
            }
            .onAppear {
                if let entry {
                    title = entry.title
                    amountText = CurrencyFormat.entryText(entry.amount)
                    dueDate = entry.dueDate ?? Date()
                    hasDueDate = entry.dueDate != nil
                    note = entry.note
                }
            }
        }
    }
}

// MARK: - Budget bearbeiten

/// Editor für das Projektbudget – ebenfalls mit klarer €-Einheit.
struct BudgetEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var plan: PaymentPlan
    let onSave: () -> Void

    @State private var budgetText = ""

    private var parsedBudget: Double? {
        CurrencyFormat.parse(budgetText)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Budget") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text("€")
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            TextField("0,00", text: $budgetText)
                                .keyboardType(.decimalPad)
                                .font(.headline.monospacedDigit())
                        }
                        if let budget = parsedBudget {
                            Text("= \(CurrencyFormat.string(budget))")
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.tint)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(.tertiarySystemFill))
                    )
                } header: {
                    Text("Budget")
                } footer: {
                    Text("Das Budget ist die Obergrenze des Projekts. Die App warnt, wenn die geplanten Zahlungen darüber liegen.")
                }
            }
            .navigationTitle("Budget festlegen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        plan.budget = parsedBudget ?? 0
                        onSave()
                        dismiss()
                    }
                    .disabled(parsedBudget == nil)
                }
            }
            .onAppear {
                budgetText = CurrencyFormat.entryText(plan.budget)
            }
        }
    }
}
