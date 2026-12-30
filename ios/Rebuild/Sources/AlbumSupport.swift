import Foundation

struct AlbumFile {
    var kind: String
    var url: URL
    var saved: Bool
}

enum AlbumStorage {
    static var lowSpace: Bool {
        let size = try? FileManager.default.temporaryDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
        return (size ?? Int64.max) < 180_000_000
    }
}
