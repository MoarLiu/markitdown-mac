import Foundation

@MainActor
final class LLMVisionSettingsStore: ObservableObject {
    private enum DefaultsKey {
        static let baseURL = "llmVision.baseURL"
        static let model = "llmVision.model"
        static let prompt = "llmVision.prompt"
    }

    private let keychainService = "com.moarliu.markitdownmac.llmVision"
    private let keychainAccount = "apiKey"

    @Published private(set) var settings: LLMVisionSettings
    @Published var saveError: String?

    init() {
        let defaults = UserDefaults.standard
        let apiKey = (try? KeychainStore.string(for: keychainService, account: keychainAccount)) ?? ""
        let baseURL = defaults.string(forKey: DefaultsKey.baseURL) ?? ""
        let model = defaults.string(forKey: DefaultsKey.model) ?? "gpt-4o"
        let prompt = defaults.string(forKey: DefaultsKey.prompt) ?? LLMVisionSettings.defaultPrompt
        self.settings = LLMVisionSettings(apiKey: apiKey, baseURL: baseURL, model: model, prompt: prompt)
    }

    func save(_ settings: LLMVisionSettings) -> Bool {
        do {
            try KeychainStore.setString(settings.apiKey, service: keychainService, account: keychainAccount)
            let defaults = UserDefaults.standard
            defaults.set(settings.baseURL, forKey: DefaultsKey.baseURL)
            defaults.set(settings.model, forKey: DefaultsKey.model)
            defaults.set(settings.prompt, forKey: DefaultsKey.prompt)
            self.settings = settings
            saveError = nil
            return true
        } catch {
            saveError = error.localizedDescription
            return false
        }
    }
}
