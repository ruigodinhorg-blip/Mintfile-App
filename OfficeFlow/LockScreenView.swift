//
//  LockScreenView.swift
//  OfficeFlow
//
//  Optionale App-Sperre: Sperransicht mit Face ID/Touch ID.
//

import SwiftUI
import LocalAuthentication

// MARK: - Sperre-Verwaltung

enum AppLockManager {
    static let enabledKey = "officeflow.appLockEnabled"

    /// Ist die App-Sperre in den Sicherheitseinstellungen aktiviert?
    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    static func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: enabledKey)
    }

    /// Menschlicher Name der Biometrie auf diesem Gerät (für Hinweistexte).
    static var biometryName: String {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return "Face ID"
        }
        switch context.biometryType {
        case .touchID: return "Touch ID"
        default: return "Face ID"
        }
    }
}

// MARK: - Sperrbildschirm

/// Vollflächige Sperransicht über der App: erst nach erfolgreicher
/// Authentifizierung (Biometrie oder Gerätecode) kommt man an die Dokumente.
struct LockScreenView: View {
    var onUnlock: () -> Void

    @State private var isAuthenticating = false

    var body: some View {
        ZStack {
            Color(.systemGroupedBackground)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                // App-Symbol
                Image(systemName: "doc.fill")
                    .font(.system(size: 56, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 112, height: 112)
                    .background(
                        RoundedRectangle(cornerRadius: 30, style: .continuous)
                            .fill(Color.accentColor)
                            .shadow(color: Color.accentColor.opacity(0.35), radius: 18, y: 8)
                    )
                    .padding(.bottom, 28)

                Text("Gesperrt")
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(Color(.darkText))
                    .padding(.bottom, 12)

                Text("Deine Dokumente sind geschützt.\nEntsperren mit \(AppLockManager.biometryName).")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 36)

                Button {
                    authenticate()
                } label: {
                    VStack(spacing: 14) {
                        Image(systemName: isAuthenticating ? "faceid" : "lock.fill")
                            .font(.system(size: 30, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(width: 88, height: 88)
                            .background(
                                Circle()
                                    .fill(Color.accentColor)
                                    .shadow(color: Color.accentColor.opacity(0.3), radius: 14, y: 6)
                            )
                            .scaleEffect(isAuthenticating ? 0.94 : 1)
                            .animation(.easeInOut(duration: 0.4).repeatForever(autoreverses: true),
                                       value: isAuthenticating)

                        Text("Entsperren")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isAuthenticating)

                Spacer()
                Spacer()

                Text("Sperre in den Einstellungen deaktivieren")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 8)
            }
            .padding(.horizontal, 32)
        }
        .task { authenticate() }
    }

    private func authenticate() {
        guard !isAuthenticating else { return }

        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // Biometrie und Gerätecode nicht verfügbar – die Sperre lässt
            // sich nicht sinnvoll aufrechterhalten, daher öffnen wir.
            onUnlock()
            return
        }

        isAuthenticating = true
        Task { @MainActor in
            defer { isAuthenticating = false }
            do {
                let success = try await context.evaluatePolicy(
                    .deviceOwnerAuthentication,
                    localizedReason: "Entsperre Mintfile, um deine Dokumente zu sehen."
                )
                if success {
                    onUnlock()
                }
            } catch {
                // Abgebrochen oder fehlgeschlagen: App bleibt gesperrt,
                // der Entsperren-Button startet einen neuen Versuch.
            }
        }
    }
}

// MARK: - Sicherheitseinstellungen

/// Kleine Einstellungsseite zum Aktivieren und Deaktivieren der App-Sperre.
struct SecuritySettingsView: View {
    @Environment(\.dismiss) private var dismiss
    // Aktueller Dokumentenbestand: nötig, um die wöchentliche
    // Zusammenfassung direkt beim Umschalten neu zu planen.
    var documents: [OfficeDocument] = []
    @State private var lockEnabled = AppLockManager.isEnabled
    // Wöchentliche Fälligkeits-Zusammenfassung (Montags-Benachrichtigung).
    @State private var weeklySummaryEnabled = WeeklyDueSummaryManager.isEnabled

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("App-Sperre aktivieren", isOn: $lockEnabled)
                } footer: {
                    if lockEnabled {
                        Text("Beim Start erscheint eine Sperransicht. Entsperren mit \(AppLockManager.biometryName) oder Gerätecode. Verlässt du die App in den Hintergrund, sperrt sie sich wieder.")
                    } else {
                        Text("Ohne Sperre hat jeder mit Zugriff auf dein Gerät Zugriff auf deine Dokumente.")
                    }
                }

                Section {
                    Toggle("Wöchentliche Zusammenfassung", isOn: $weeklySummaryEnabled)
                } footer: {
                    Text("Jeden Montagmorgen erhältst du eine Benachrichtigung, wie viele Dokumente diese Woche fällig sind – mit Hinweis auf die nächste Fälligkeit.")
                }
            }
            .navigationTitle("Sicherheit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .onChange(of: lockEnabled) { _, newValue in
                AppLockManager.setEnabled(newValue)
            }
            .onChange(of: weeklySummaryEnabled) { _, newValue in
                WeeklyDueSummaryManager.setEnabled(newValue)
                Task {
                    if newValue {
                        _ = await ReminderManager.requestAuthorization()
                    }
                    await WeeklyDueSummaryManager.refresh(documents: documents)
                }
            }
        }
    }
}