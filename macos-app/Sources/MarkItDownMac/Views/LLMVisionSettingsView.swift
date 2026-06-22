import SwiftUI

struct LLMVisionSettingsView: View {
    @ObservedObject var store: LLMVisionSettingsStore
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var apiKey: String
    @State private var baseURL: String
    @State private var model: String
    @State private var prompt: String

    init(store: LLMVisionSettingsStore, onSaved: @escaping () -> Void) {
        self.store = store
        self.onSaved = onSaved
        _apiKey = State(initialValue: store.settings.apiKey)
        _baseURL = State(initialValue: store.settings.baseURL)
        _model = State(initialValue: store.settings.model)
        _prompt = State(initialValue: store.settings.prompt)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("LLM Vision OCR")
                .font(.title3.weight(.semibold))

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    Text("API Key")
                    SecureField("sk-...", text: $apiKey)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 360)
                }

                GridRow {
                    Text("Base URL")
                    TextField("默认 OpenAI", text: $baseURL)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 360)
                }

                GridRow {
                    Text("Model")
                    TextField("gpt-4o", text: $model)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Prompt")
                TextEditor(text: $prompt)
                    .font(.body)
                    .frame(width: 470, height: 110)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                    )
            }

            if let saveError = store.saveError {
                Text(saveError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("取消") {
                    dismiss()
                }
                Button("保存") {
                    let next = LLMVisionSettings(
                        apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
                        baseURL: baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                        model: model.trimmingCharacters(in: .whitespacesAndNewlines),
                        prompt: prompt.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                    if store.save(next) {
                        onSaved()
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 540)
    }
}
