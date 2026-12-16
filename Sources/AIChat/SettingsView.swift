import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @AppStorage("api.baseURL") private var baseURL = "https://api.mistral.ai/v1"
    @AppStorage("api.key") private var apiKey = ""
    @AppStorage("api.model") private var model = "mistral-large-latest"
    @AppStorage("api.systemPrompt") private var systemPrompt = "Du bist ein hilfreicher Assistent. Antworte auf Deutsch, es sei denn, der Nutzer schreibt in einer anderen Sprache."

    var body: some View {
        NavigationStack {
            Form {
                Section("Anbieter") {
                    Menu {
                        Button("Mistral") { apply(baseURL: "https://api.mistral.ai/v1", model: "mistral-large-latest") }
                        Button("OpenAI") { apply(baseURL: "https://api.openai.com/v1", model: "gpt-4o-mini") }
                    } label: {
                        Label("Voreinstellung laden", systemImage: "square.and.arrow.down")
                    }
                }

                Section("API") {
                    TextField("Base-URL", text: $baseURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    SecureField("API-Key", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Modell (z. B. mistral-large-latest)", text: $model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("System-Prompt") {
                    TextField("Text", text: $systemPrompt, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section {
                    Text("Der API-Key wird in den App-Einstellungen des Geräts gespeichert. Nutze in Swift Playgrounds nur Test-Keys und widerrufe sie, wenn du die App nicht mehr brauchst.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
    }

    private func apply(baseURL newBaseURL: String, model newModel: String) {
        baseURL = newBaseURL
        model = newModel
    }
}
