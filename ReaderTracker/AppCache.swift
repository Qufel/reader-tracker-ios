import Foundation
import OSLog

enum AppCache {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "ReaderTracker",
        category: "Cache"
    )

    private static var directory: URL {
        URL.cachesDirectory.appendingPathComponent("ReaderTracker", isDirectory: true)
    }

    static func clear() {
        clear(directory: directory, urlCache: .shared)
    }

    static func clear(directory: URL, urlCache: URLCache) {
        urlCache.removeAllCachedResponses()

        guard FileManager.default.fileExists(atPath: directory.path) else { return }

        do {
            try FileManager.default.removeItem(at: directory)
        } catch {
            logger.error("Failed to clear app cache: \(error.localizedDescription, privacy: .public)")
        }
    }
}
