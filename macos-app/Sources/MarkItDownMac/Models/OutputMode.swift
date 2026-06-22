import Foundation

enum OutputMode: String, CaseIterable, Identifiable {
    case nextToSource
    case selectedFolder

    var id: String { rawValue }

    var label: String {
        switch self {
        case .nextToSource:
            return "源文件旁"
        case .selectedFolder:
            return "指定目录"
        }
    }
}
