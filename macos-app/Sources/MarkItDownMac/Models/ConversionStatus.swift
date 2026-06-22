import Foundation

enum ConversionStatus: String, Codable, Hashable {
    case pending
    case converting
    case done
    case needsOCR
    case failed

    var label: String {
        switch self {
        case .pending:
            return "待转换"
        case .converting:
            return "转换中"
        case .done:
            return "已完成"
        case .needsOCR:
            return "需 OCR"
        case .failed:
            return "失败"
        }
    }

    var systemImage: String {
        switch self {
        case .pending:
            return "clock"
        case .converting:
            return "arrow.triangle.2.circlepath"
        case .done:
            return "checkmark.circle.fill"
        case .needsOCR:
            return "exclamationmark.triangle.fill"
        case .failed:
            return "xmark.octagon.fill"
        }
    }

    var isConverted: Bool {
        switch self {
        case .done, .needsOCR:
            return true
        case .pending, .converting, .failed:
            return false
        }
    }
}
