import Foundation

extension URL {
    func relativePath(from root: URL) -> String? {
        let rootPath = root.standardizedFileURL.path
        let filePath = standardizedFileURL.path
        guard filePath == rootPath || filePath.hasPrefix(rootPath + "/") else {
            return nil
        }
        return String(filePath.dropFirst(rootPath.count + (filePath == rootPath ? 0 : 1)))
    }
}
