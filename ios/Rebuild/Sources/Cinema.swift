import UIKit
import AVFoundation
import UniformTypeIdentifiers

struct FilmCube {
    let dim:Int
    let bytes:Data
    static func parse(_ data:Data, ext:String) throws -> FilmCube {
        let bad = PanoError.message("请使用 2–64 阶标准 .cube、方格或横排 LUT 图片。")
        var n = 0, values = [Float]()
        if ext == "cube" {
            guard let source = String(data:data,encoding:.utf8) else { throw bad }
            for line in source.split(whereSeparator: { $0.isNewline }) {
                let tokens = line.prefix(while: { $0 != "#" }).split(whereSeparator: { $0.isWhitespace })
                guard let key = tokens.first else { continue }
                if key == "TITLE" { continue }
                if key == "LUT_3D_SIZE",tokens.count == 2,let count = Int(tokens[1]),(2...64).contains(count) {
                    n = count; continue
                }
                if key == "DOMAIN_MIN" || key == "DOMAIN_MAX" {
                    let expected:Float = key == "DOMAIN_MIN" ? 0 : 1
                    guard tokens.count == 4, tokens.dropFirst().allSatisfy({ Float($0) == expected }) else { throw bad }
                    continue
                }
                let colors = tokens.compactMap { Float($0) }
                guard n>0, values.count < n*n*n*4, colors.count == 3,colors.allSatisfy({ $0.isFinite }) else { throw bad }
                values.append(contentsOf:colors.map { min(1,max(0,$0)) }); values.append(1)
            }
        } else {
            guard let dims = PanoStore.bounds(data),dims.0 <= 4096,dims.1 <= 4096,
                  let img = PanoStore.decode(data,maxW:4096),let rgba = PanoStore.rgbaBytes(img) else { throw bad }
            let w = img.width,h = img.height
            n = Int(pow(Double(w*h),1.0/3.0).rounded())
            guard (2...64).contains(n),w*h == n*n*n,w%n == 0,h%n == 0 else { throw bad }
            for b in 0..<n {
                for g in 0..<n {
                    for r in 0..<n {
                        let x = b%(w/n)*n+r, y = b/(w/n)*n+g, j = (y*w+x)*4
                        for i in 0..<3 { values.append(Float(rgba[j+i])/255) }
                        values.append(1)
                    }
                }
            }
        }
        guard n >= 2,values.count == n*n*n*4 else { throw bad }
        return FilmCube(dim:n,bytes:values.withUnsafeBytes { Data($0) })
    }
}

enum Cinema {
    static let root = SkinLibrary.folder.appendingPathComponent("LUT")
    static let stock = ["原画面","暖调负片","冷调都市","黑白银幕","褪色胶片"]
    static let defaults = UserDefaults.standard
    static let cache = NSCache<NSString,NSData>()
    static var choice: String {
        get { defaults.string(forKey:"film.look") ?? stock[0] }
        set { defaults.set(newValue,forKey:"film.look") }
    }
    static var amount:Double {
        get { defaults.object(forKey:"film.power") as? Double ?? 0.85 }
        set { defaults.set(newValue,forKey:"film.power") }
    }
    static var sharp: Bool { defaults.bool(forKey:"film.sharp") }
    static var stabilizer: Int {
        (VideoStabilization(rawValue: defaults.integer(forKey: "film.stabilizer")) ?? .off).rawValue
    }
    static var files:[String] {
        ((try? FileManager.default.contentsOfDirectory(atPath:root.path)) ?? []).filter { $0.hasSuffix(".lut") }.sorted()
    }
    static func add(_ data:Data,name:String) throws {
        let ext = (name as NSString).pathExtension.lowercased()
        let cube = try FilmCube.parse(data,ext:ext)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        let short = String(((name as NSString).lastPathComponent as NSString).deletingPathExtension.prefix(30))
        let file = short + "-" + String(UUID().uuidString.prefix(6)) + ".lut"
        try cube.bytes.write(to:root.appendingPathComponent(file),options:.atomic)
        choice = file
    }
    static func process(_ image:CIImage, name:String, amount:Double, sharpen:Bool) -> CIImage {
        var out = image
        switch name {
        case stock[1]: out = image.applyingFilter("CIPhotoEffectTransfer")
        case stock[2]: out = image.applyingFilter("CIPhotoEffectProcess")
        case stock[3]: out = image.applyingFilter("CIPhotoEffectNoir")
        case stock[4]: out = image.applyingFilter("CIPhotoEffectFade")
        default:
            if name.hasSuffix(".lut"), name == (name as NSString).lastPathComponent {
                let key = name as NSString
                if cache.object(forKey:key) == nil, let d = try? Data(contentsOf:root.appendingPathComponent(name)) {
                    cache.setObject(d as NSData,forKey:key,cost:d.count)
                }
                if let d = cache.object(forKey:key) {
                    let n = Int(pow(Double(d.length/16),1.0/3.0).rounded())
                    if (2...64).contains(n), d.length == n*n*n*16 {
                        out = image.applyingFilter("CIColorCubeWithColorSpace",parameters:[
                            "inputCubeDimension":n,"inputCubeData":d,"inputColorSpace":CGColorSpace(name:CGColorSpace.sRGB)!])
                    }
                }
            }
        }
        if name != stock[0],amount < 1 {
            out = image.applyingFilter("CIDissolveTransition",parameters:["inputTargetImage":out,"inputTime":amount])
        }
        if sharpen {
            // Suppress fine sensor noise before a local luminance edge pass.
            let k = min(1.0,Double(image.extent.width)/1920)
            out = out.clampedToExtent().applyingFilter("CINoiseReduction",parameters:["inputNoiseLevel":0.018,"inputSharpness":0.2])
                .applyingFilter("CISharpenLuminance",parameters:["inputSharpness":0.24+0.32*k,"inputRadius":1.1])
        }
        return out.cropped(to:image.extent)
    }
}
