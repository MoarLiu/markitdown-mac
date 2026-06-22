import Foundation

struct LLMVisionSettings: Equatable {
    var apiKey: String
    var baseURL: String
    var model: String
    var prompt: String

    static let defaultPrompt = "Extract all text from this image. Return only the extracted text, preserving the original reading order and table structure when possible."

    static let empty = LLMVisionSettings(
        apiKey: "",
        baseURL: "",
        model: "gpt-4o",
        prompt: defaultPrompt
    )

    var isConfigured: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
