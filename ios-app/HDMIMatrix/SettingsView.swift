import MatrixKit
import SwiftUI

/// Where the matrix lives and how to log in to it.
struct SettingsView: View {
    @Environment(ConnectionSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var host = ""
    @State private var username = ""
    @State private var password = ""
    @State private var demoMode = false

    var body: some View {
        NavigationStack {
            Form {
                if let message = settings.errorMessage {
                    Text(message)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("settings-error")
                }
                if settings.saving { ProgressView("Saving…") }
                Section {
                    Toggle("Demo mode", isOn: $demoMode)
                        .tint(.green) // on/off color stays fixed under a holiday theme
                        .accessibilityIdentifier("demo-toggle")
                } footer: {
                    Text("Uses a simulated matrix — no hardware needed.")
                }

                Section {
                    LabeledContent("Host") {
                        TextField("Host", text: $host, prompt: Text("matrix.local"))
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.URL)
                    }
                    LabeledContent("Username") {
                        TextField("Username", text: $username)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Password") {
                        SecureField("Password", text: $password)
                            .multilineTextAlignment(.trailing)
                    }
                } header: {
                    Text("Matrix")
                } footer: {
                    Text("The app talks to the matrix directly over your local network. The default login is admin / admin.")
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(demoMode)
            }
            .disabled(settings.saving)
            .interactiveDismissDisabled(settings.saving)
            .navigationTitle("Connection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(settings.saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            if await settings.save(
                                host: host, username: username, password: password, demoMode: demoMode
                            ) {
                                dismiss()
                            }
                        }
                    }
                    .disabled(settings.saving || (!demoMode && MatrixClient.normalizeHost(host) == nil))
                }
            }
            .onAppear {
                settings.clearSaveError()
                host = settings.host
                username = settings.username
                password = settings.password
                demoMode = settings.demoMode
            }
        }
    }
}
