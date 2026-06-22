import Foundation

enum ByteCountFormat {
    static func string(from byteCount: Int64?) -> String {
        guard let byteCount else { return "-" }
        return ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
    }
}
