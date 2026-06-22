import Foundation

@MainActor
final class ConversionStore: ObservableObject {
    private enum StoreError: LocalizedError {
        case missingOutputDirectory

        var errorDescription: String? {
            switch self {
            case .missingOutputDirectory:
                return "请选择输出目录"
            }
        }
    }

    @Published var items: [DocumentItem] = []
    @Published var selectedItemID: DocumentItem.ID?
    @Published var outputMode: OutputMode = .nextToSource
    @Published var outputDirectory: URL?
    @Published var overwriteExisting = false
    @Published var isConverting = false

    private let converter: ConversionService

    init(converter: ConversionService = ConversionService()) {
        self.converter = converter
    }

    var selectedItem: DocumentItem? {
        guard let selectedItemID else { return nil }
        return items.first { $0.id == selectedItemID }
    }

    var pendingCount: Int {
        items.filter { $0.status == .pending || $0.status == .failed }.count
    }

    var completedCount: Int {
        items.filter { $0.status.isConverted }.count
    }

    func addURLs(_ urls: [URL]) {
        let newItems = urls.flatMap { collectItems(from: $0) }
        appendItems(newItems)
    }

    func addDirectory(_ directory: URL) {
        appendItems(collectItems(from: directory, sourceRoot: directory))
    }

    func clear() {
        guard !isConverting else { return }
        items.removeAll()
        selectedItemID = nil
    }

    func resetFailedAndCompleted() {
        items = items.map { item in
            var copy = item
            copy.status = .pending
            copy.outputURL = nil
            copy.warningMessage = nil
            copy.errorMessage = nil
            return copy
        }
    }

    func convertAll() {
        guard !isConverting else { return }
        guard !items.isEmpty else { return }
        guard outputMode == .nextToSource || outputDirectory != nil else { return }

        isConverting = true

        Task {
            for item in items where !item.status.isConverted {
                guard !Task.isCancelled else { break }
                await convert(itemID: item.id)
            }
            isConverting = false
        }
    }

    func retryWithLLMVisionOCR(itemID: DocumentItem.ID, settings: LLMVisionSettings) {
        guard !isConverting else { return }
        guard settings.isConfigured else { return }
        guard items.contains(where: { $0.id == itemID }) else { return }

        isConverting = true

        Task {
            await convert(itemID: itemID, mode: .llmVisionOCR(settings), reuseExistingOutput: true)
            isConverting = false
        }
    }

    private func convert(
        itemID: DocumentItem.ID,
        mode: ConversionService.ConversionMode = .standard,
        reuseExistingOutput: Bool = false
    ) async {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        let item = items[index]

        do {
            let outputURL = try reuseExistingOutput ? (item.outputURL ?? resolvedOutputURL(for: item)) : resolvedOutputURL(for: item)
            items[index].status = .converting
            items[index].outputURL = outputURL
            items[index].warningMessage = nil
            items[index].errorMessage = nil

            try await converter.convert(input: item.url, output: outputURL, mode: mode)

            if let completedIndex = items.firstIndex(where: { $0.id == itemID }) {
                if let warning = ConversionQualityInspector.warning(forMarkdownAt: outputURL) {
                    items[completedIndex].status = .needsOCR
                    items[completedIndex].warningMessage = warning
                } else {
                    items[completedIndex].status = .done
                    items[completedIndex].warningMessage = nil
                }
                items[completedIndex].outputURL = outputURL
            }
        } catch {
            if let failedIndex = items.firstIndex(where: { $0.id == itemID }) {
                items[failedIndex].status = .failed
                items[failedIndex].errorMessage = error.localizedDescription
            }
        }
    }

    private func appendItems(_ newItems: [DocumentItem]) {
        guard !newItems.isEmpty else { return }

        var knownPaths = Set(items.map { $0.url.path })
        let filtered = newItems.filter { item in
            knownPaths.insert(item.url.path).inserted
        }

        items.append(contentsOf: filtered)
        if selectedItemID == nil {
            selectedItemID = items.first?.id
        }
    }

    private func collectItems(from url: URL, sourceRoot: URL? = nil) -> [DocumentItem] {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            return []
        }

        if isDirectory.boolValue {
            let root = sourceRoot ?? url
            guard let enumerator = FileManager.default.enumerator(
                at: url,
                includingPropertiesForKeys: [.isRegularFileKey, .isHiddenKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else {
                return []
            }

            return enumerator.compactMap { candidate in
                guard let fileURL = candidate as? URL else { return nil }
                let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isHiddenKey])
                guard values?.isRegularFile == true, values?.isHidden != true else { return nil }
                return DocumentItem(url: fileURL, sourceRoot: root, relativePath: fileURL.relativePath(from: root))
            }
        }

        return [DocumentItem(url: url, sourceRoot: sourceRoot, relativePath: sourceRoot.flatMap { url.relativePath(from: $0) })]
    }

    private func resolvedOutputURL(for item: DocumentItem) throws -> URL {
        let proposed: URL

        switch outputMode {
        case .nextToSource:
            proposed = markdownURL(nextTo: item.url)
        case .selectedFolder:
            guard let outputDirectory else {
                throw StoreError.missingOutputDirectory
            }
            proposed = markdownURL(in: outputDirectory, for: item)
        }

        return overwriteExisting ? proposed : uniqueOutputURL(proposed)
    }

    private func markdownURL(nextTo source: URL) -> URL {
        if source.pathExtension.lowercased() == "md" {
            return source.deletingPathExtension().appendingPathExtension("converted").appendingPathExtension("md")
        }
        return source.deletingPathExtension().appendingPathExtension("md")
    }

    private func markdownURL(in directory: URL, for item: DocumentItem) -> URL {
        let relative = item.relativePath ?? item.url.lastPathComponent
        let relativeURL = URL(fileURLWithPath: relative)
        let markdownRelative = relativeURL.pathExtension.lowercased() == "md"
            ? relativeURL.deletingPathExtension().appendingPathExtension("converted").appendingPathExtension("md")
            : relativeURL.deletingPathExtension().appendingPathExtension("md")
        return directory.appendingPathComponent(markdownRelative.relativePath)
    }

    private func uniqueOutputURL(_ url: URL) -> URL {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return url
        }

        let directory = url.deletingLastPathComponent()
        let baseName = url.deletingPathExtension().lastPathComponent
        let pathExtension = url.pathExtension
        var counter = 2

        while true {
            let candidate = directory.appendingPathComponent("\(baseName) \(counter)").appendingPathExtension(pathExtension)
            if !FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            counter += 1
        }
    }
}
