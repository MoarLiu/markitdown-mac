import Foundation

struct DocumentItem: Identifiable, Hashable {
    let id: UUID
    let url: URL
    let sourceRoot: URL?
    let relativePath: String?
    let byteCount: Int64?
    var status: ConversionStatus
    var outputURL: URL?
    var warningMessage: String?
    var errorMessage: String?

    init(url: URL, sourceRoot: URL? = nil, relativePath: String? = nil) {
        self.id = UUID()
        self.url = url.standardizedFileURL
        self.sourceRoot = sourceRoot?.standardizedFileURL
        self.relativePath = relativePath
        self.byteCount = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize.map(Int64.init)
        self.status = .pending
    }

    var displayName: String {
        relativePath ?? url.lastPathComponent
    }

    var folderPath: String {
        url.deletingLastPathComponent().path
    }
}
