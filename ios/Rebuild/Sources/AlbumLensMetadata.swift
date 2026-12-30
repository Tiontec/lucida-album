import AVFoundation
import ImageIO
import Photos

/// The camera app's private lens.json is not shared with this app. Read only
/// original metadata that PhotoKit can provide locally, one asset at a time.
extension LensInfo {
    private final class CachedLens: NSObject {
        let value: LensInfo
        init(_ value: LensInfo) { self.value = value }
    }
    private static let localCache: NSCache<NSString, CachedLens> = {
        let cache = NSCache<NSString, CachedLens>()
        cache.countLimit = 8000
        return cache
    }()

    static func local(_ entry: DualEntry) async -> LensInfo? {
        let key = (entry.id + "#" + String(entry.ph?.modificationDate?.timeIntervalSince1970 ?? 0)) as NSString
        if let hit = localCache.object(forKey:key) { return hit.value }
        if let local = read(entry.id), local.mm > 0 { return local }
        let result: LensInfo?
        switch entry {
        case .asset(let asset):
            if asset.mediaSubtypes.contains(.photoScreenshot) { return nil }
            let options = PHContentEditingInputRequestOptions()
            options.isNetworkAccessAllowed = false
            // Request access to the pre-adjustment original for metadata only.
            options.canHandleAdjustmentData = { _ in true }
            let input: PHContentEditingInput? = await withCheckedContinuation { reply in
                asset.requestContentEditingInput(with:options) { source,_ in reply.resume(returning:source) }
            }
            guard let input = input, !Task.isCancelled else { return nil }
            result = autoreleasepool {
                if entry.isVideo, let movie = input.audiovisualAsset { return fromMovie(movie) }
                guard let url = input.fullSizeImageURL else { return nil }
                return fromPhoto(url)
            }
        case .file(let file):
            guard file.url.isFileURL else { return nil }
            result = autoreleasepool {
                entry.isVideo ? fromMovie(AVURLAsset(url:file.url)) : fromPhoto(file.url)
            }
        }
        // A cloud-only item may become local later. Do not cache misses.
        if let result = result { localCache.setObject(CachedLens(result),forKey:key) }
        return result
    }

    private static func fromPhoto(_ url: URL) -> LensInfo? {
        let options = [kCGImageSourceShouldCache:false] as CFDictionary
        guard url.isFileURL, let source = CGImageSourceCreateWithURL(url as CFURL,options),
              let props = CGImageSourceCopyPropertiesAtIndex(source,0,options) as? [CFString:Any],
              let exif = props[kCGImagePropertyExifDictionary] as? [CFString:Any] else { return nil }
        return classify(model:exif[kCGImagePropertyExifLensModel] as? String,
                        equivalent:(exif[kCGImagePropertyExifFocalLenIn35mmFilm] as? NSNumber)?.doubleValue)
    }

    private static func fromMovie(_ movie: AVAsset) -> LensInfo? {
        let track = movie.tracks(withMediaType:.video).first
        let tags = movie.metadata(forFormat:.quickTimeMetadata) + (track?.metadata(forFormat:.quickTimeMetadata) ?? [])
        func tag(_ id: AVMetadataIdentifier?) -> AVMetadataItem? {
            guard let id = id else { return nil }
            return tags.first { $0.identifier == id }
        }
        let lens = tag(CaptureOrigin.lensModelID)?.stringValue ?? ""
        let position = AVMetadataItem.identifier(forKey:"com.apple.quicktime.camera.position" as NSString, keySpace:.quickTimeMetadata)
        let facing = tag(position)?.stringValue ?? ""
        let focal = tag(CaptureOrigin.focalLengthID)
        let length = focal?.numberValue?.doubleValue ?? focal?.stringValue.flatMap { Double($0) }
        return classify(model:lens + " " + facing, equivalent:length)
    }

    // Use the camera's original 20/45 mm thresholds. Physical focal lengths
    // cannot be substituted for a missing 35 mm equivalent.
    static func classify(model: String?, equivalent: Double?) -> LensInfo? {
        let lens = (model ?? "").lowercased().filter { !$0.isWhitespace && $0 != "-" }
        let mm = equivalent.flatMap { (1...10000).contains($0) ? Int($0.rounded()) : nil } ?? 0
        let name: String
        if ["front","truedepth","前置","前摄"].contains(where:{ lens.contains($0) }) { name = "前置" }
        else if mm > 0 { name = mm < 20 ? "超广角" : (mm >= 45 ? "长焦视角" : "主摄视角") }
        else if lens.contains("ultrawide") || lens.contains("超广角") { name = "超广角" }
        else if lens.contains("telephoto") || lens.contains("长焦") { name = "长焦视角" }
        else { return nil }
        return LensInfo(name:name,mm:mm)
    }
}
