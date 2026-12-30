import AVFoundation
import Photos
import ImageIO
import CoreImage

/// 在相机生成文件时写入标识，不给相册导入、分享或普通编辑的副本盖章。
enum CaptureOrigin {
    static let signature = "Lucida.Camera.iOS/1"
    static let deviceName: String = {
        var hardware = utsname()
        uname(&hardware)
        let capacity = MemoryLayout.size(ofValue: hardware.machine)
        let code = withUnsafePointer(to: &hardware.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: capacity) { String(cString: $0) }
        }
        // 依据 Apple 硬件标识对应的机型名，未知机型保留真实标识。
        let names: [String:String] = [
            "iPhone10,1": "iPhone 8",
            "iPhone10,2": "iPhone 8 Plus",
            "iPhone10,3": "iPhone X",
            "iPhone10,4": "iPhone 8",
            "iPhone10,5": "iPhone 8 Plus",
            "iPhone10,6": "iPhone X",
            "iPhone11,2": "iPhone XS",
            "iPhone11,4": "iPhone XS Max",
            "iPhone11,6": "iPhone XS Max",
            "iPhone11,8": "iPhone XR",
            "iPhone12,1": "iPhone 11",
            "iPhone12,3": "iPhone 11 Pro",
            "iPhone12,5": "iPhone 11 Pro Max",
            "iPhone12,8": "iPhone SE (2020)",
            "iPhone13,1": "iPhone 12 mini",
            "iPhone13,2": "iPhone 12",
            "iPhone13,3": "iPhone 12 Pro",
            "iPhone13,4": "iPhone 12 Pro Max",
            "iPhone14,2": "iPhone 13 Pro",
            "iPhone14,3": "iPhone 13 Pro Max",
            "iPhone14,4": "iPhone 13 mini",
            "iPhone14,5": "iPhone 13",
            "iPhone14,6": "iPhone SE (3rd generation)",
            "iPhone14,7": "iPhone 14",
            "iPhone14,8": "iPhone 14 Plus",
            "iPhone15,2": "iPhone 14 Pro",
            "iPhone15,3": "iPhone 14 Pro Max",
            "iPhone15,4": "iPhone 15",
            "iPhone15,5": "iPhone 15 Plus",
            "iPhone16,1": "iPhone 15 Pro",
            "iPhone16,2": "iPhone 15 Pro Max",
            "iPhone17,1": "iPhone 16 Pro",
            "iPhone17,2": "iPhone 16 Pro Max",
            "iPhone17,3": "iPhone 16",
            "iPhone17,4": "iPhone 16 Plus",
            "iPhone17,5": "iPhone 16e",
            "iPhone18,1": "iPhone 17 Pro",
            "iPhone18,2": "iPhone 17 Pro Max",
            "iPhone18,3": "iPhone 17",
            "iPhone18,4": "iPhone Air",
            "iPhone18,5": "iPhone 17e",
            "iPhone19,2": "iPhone 18 Pro",
            "iPhone19,3": "iPhone 18 Pro Max",
            "iPhone19,4": "iPhone Duo",
            "iPhone19,7": "iPhone 18 Pro Max",
            "iPhone8,1": "iPhone 6s",
            "iPhone8,2": "iPhone 6s+",
            "iPhone8,4": "iPhone SE",
            "iPhone9,1": "iPhone 7",
            "iPhone9,2": "iPhone 7 Plus",
            "iPhone9,3": "iPhone 7",
            "iPhone9,4": "iPhone 7 Plus"
        ]
        return names[code] ?? code
    }()

    static let lensModelID = AVMetadataItem.identifier(forKey: "com.apple.quicktime.camera.lens_model" as NSString, keySpace: .quickTimeMetadata)
    static let focalLengthID = AVMetadataItem.identifier(forKey: "com.apple.quicktime.camera.focal_length.35mm_equivalent" as NSString, keySpace: .quickTimeMetadata)

    static func options(for url: URL) -> PHAssetResourceCreationOptions {
        let opt = PHAssetResourceCreationOptions()
        opt.originalFilename = "Lucida_Capture_\(UUID().uuidString).\(url.pathExtension)"
        return opt
    }

    static func namedCapture(_ name: String, registered: Bool) -> Bool {
        let stem = (name as NSString).deletingPathExtension
        let prefix = "Lucida_Capture_"
        if stem.hasPrefix(prefix), UUID(uuidString: String(stem.dropFirst(prefix.count))) != nil { return true }
        if stem.hasPrefix("澄影双摄_"),stem.range(of: #"^澄影双摄_[0-9]{8}_[0-9]{6}_[0-9]{3}$"#, options:.regularExpression) != nil { return true }
        if stem.hasPrefix("pro-"), UUID(uuidString:String(stem.dropFirst(4))) != nil { return registered }
        // 老版的导入和普通编辑也会登记 UUID 文件，不能把它们当作拍摄证据。
        return registered && UUID(uuidString:stem) == nil && !stem.hasPrefix("IMG_")
    }

    static func hasMarker(_ data: Data, properties: [CFString:Any]? = nil) -> Bool {
        var metadata = properties
        if metadata == nil, let source = CGImageSourceCreateWithData(data as CFData, nil) {
            metadata = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString:Any]
        }
        if let tiff = metadata?[kCGImagePropertyTIFFDictionary] as? [CFString:Any],
           let software = tiff[kCGImagePropertyTIFFSoftware] as? String,
           software.hasPrefix(signature + " ") { return true }
        // 旧 HTML 随行 JPG 的两类 APP15 数据段。只在 JPEG 段边界识别。
        guard data.starts(with: [255,216]) else { return false }
        var pos = 2, meta = false, raw = false
        while pos + 4 <= data.count && data[pos] == 255 {
            let marker = data[pos+1]
            if marker == 0xda || marker == 0xd9 { break }
            let end = pos + 2 + Int(data[pos+2])*256 + Int(data[pos+3])
            guard end >= pos+4, end <= data.count else { break }
            if marker == 0xef {
                let payload = data[(pos+4)..<end]
                if payload.starts(with: "LUCMETA\0".utf8) { meta = true }
                if payload.starts(with: "LUCRAW\0".utf8) { raw = true }
                if meta && raw { return true }
            }
            pos = end
        }
        return false
    }
}

/// 只检查可见项，最多保留文件头 512 KiB，不为识别来源下载 iCloud 原件。
final class OriginReader {
    private let queue: OperationQueue = {
        let q = OperationQueue(); q.maxConcurrentOperationCount = 2; q.qualityOfService = .utility; return q
    }()
    private var cache = [String:Bool]()
    private static let names = NSCache<NSString,NSNumber>()
    static func matches(_ asset:PHAsset, known:Bool) -> Bool {
        let key = (asset.localIdentifier + (known ? "#1" : "#0")) as NSString
        if let hit = names.object(forKey:key) { return hit.boolValue }
        let resources = PHAssetResource.assetResources(for:asset)
        let hit = resources.contains { CaptureOrigin.namedCapture($0.originalFilename,registered:known) }
        if !resources.isEmpty { names.setObject(NSNumber(value:hit),forKey:key) }
        return hit
    }
    var confirmed:Set<String> { Set(cache.compactMap { $0.value ? $0.key : nil }) }
    func check(_ asset: PHAsset, registered: Bool, completion: @escaping (Bool) -> Void) {
        let key = asset.localIdentifier
        if let value = cache[key] { completion(value); return }
        queue.addOperation { [weak self] in
            let resources = PHAssetResource.assetResources(for: asset)
            var mine = resources.contains { CaptureOrigin.namedCapture($0.originalFilename, registered: registered) }
            if !mine, let original = resources.first(where: { $0.type == .photo }) {
                let options = PHAssetResourceRequestOptions(); options.isNetworkAccessAllowed = false
                let done = DispatchSemaphore(value: 0)
                let lock = NSLock()
                var prefix = Data()
                let manager = PHAssetResourceManager.default()
                let request = manager.requestData(for: original, options: options, dataReceivedHandler: { chunk in
                    lock.lock(); defer { lock.unlock() }
                    let room = 524288 - prefix.count
                    if room > 0 { prefix.append(chunk.prefix(room)) }
                    if room > 0 && prefix.count == 524288 { done.signal() }
                }, completionHandler: { _ in done.signal() })
                _ = done.wait(timeout: .now() + 3)
                manager.cancelDataRequest(request)
                lock.lock(); let header = prefix; lock.unlock()
                mine = CaptureOrigin.hasMarker(header)
            }
            let value = mine
            DispatchQueue.main.async { [weak self] in self?.cache[key] = value; completion(value) }
        }
    }
}
