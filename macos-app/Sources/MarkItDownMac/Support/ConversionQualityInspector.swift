import Foundation

enum ConversionQualityInspector {
    private static let cidPattern = try! NSRegularExpression(pattern: #"\(cid:\d+\)"#)

    static func warning(forMarkdownAt url: URL) -> String? {
        guard let markdown = try? String(contentsOf: url, encoding: .utf8) else {
            return nil
        }

        let range = NSRange(markdown.startIndex..<markdown.endIndex, in: markdown)
        let matches = cidPattern.matches(in: markdown, range: range)
        let cidCount = matches.count
        guard cidCount >= 5 else {
            return nil
        }

        let cidCharacterCount = matches.reduce(0) { $0 + $1.range.length }
        let visibleCharacterCount = max(markdown.unicodeScalars.filter { !$0.properties.isWhitespace }.count, 1)
        let cidRatio = Double(cidCharacterCount) / Double(visibleCharacterCount)

        guard cidCount >= 12 || cidRatio >= 0.08 else {
            return nil
        }

        return "检测到 \(cidCount) 个 CID 占位符，PDF 文本层可能不可读，建议使用 OCR。"
    }
}
