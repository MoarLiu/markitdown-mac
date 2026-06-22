import Foundation

struct ConversionService {
    enum ConversionError: LocalizedError {
        case runnerNotFound
        case failed(status: Int32, message: String)

        var errorDescription: String? {
            switch self {
            case .runnerNotFound:
                return "未找到内置 MarkItDown 转换器。请通过 script/build_and_run.sh 构建 App。"
            case .failed(let status, let message):
                return message.isEmpty ? "转换失败，退出码 \(status)" : "\(message)（退出码 \(status)）"
            }
        }
    }

    private let runnerURL: URL

    enum ConversionMode {
        case standard
        case llmVisionOCR(LLMVisionSettings)
    }

    init() {
        self.runnerURL = Self.resolveRunnerURL()
    }

    func convert(input: URL, output: URL, mode: ConversionMode = .standard) async throws {
        guard FileManager.default.isExecutableFile(atPath: runnerURL.path) else {
            throw ConversionError.runnerNotFound
        }

        try FileManager.default.createDirectory(
            at: output.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let process = Process()
        process.executableURL = runnerURL
        process.arguments = arguments(input: input, output: output, mode: mode)
        process.environment = environment(mode: mode)

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { process in
                let outputText = String(data: stdout.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                let errorText = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""

                if process.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    let message = errorText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? outputText.trimmingCharacters(in: .whitespacesAndNewlines)
                        : errorText.trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.resume(throwing: ConversionError.failed(status: process.terminationStatus, message: message))
                }
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    private func arguments(input: URL, output: URL, mode: ConversionMode) -> [String] {
        var arguments = [input.path, "--output", output.path]

        if case .llmVisionOCR(let settings) = mode {
            arguments.append("--force-llm-ocr")
            arguments.append(contentsOf: ["--llm-model", settings.model])

            if !settings.baseURL.isEmpty {
                arguments.append(contentsOf: ["--llm-base-url", settings.baseURL])
            }

            if !settings.prompt.isEmpty {
                arguments.append(contentsOf: ["--llm-prompt", settings.prompt])
            }
        }

        return arguments
    }

    private func environment(mode: ConversionMode) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        if case .llmVisionOCR(let settings) = mode {
            environment["MARKITDOWN_LLM_API_KEY"] = settings.apiKey
        }
        return environment
    }

    private static func resolveRunnerURL() -> URL {
        if let bundled = Bundle.main.resourceURL?
            .appendingPathComponent("MarkItDownRunner", isDirectory: true)
            .appendingPathComponent("markitdown-runner") {
            return bundled
        }

        if let environmentPath = ProcessInfo.processInfo.environment["MARKITDOWN_RUNNER"] {
            return URL(fileURLWithPath: environmentPath)
        }

        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("build/pyinstaller-dist/markitdown-runner/markitdown-runner")
    }
}
