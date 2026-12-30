import UIKit
import AVFoundation
import Vision
import CryptoKit
import MetricKit

struct CaptureNote:Codable {
    var version = AppInfo.version
    var build = AppInfo.build
    var device = CaptureOrigin.deviceName
    var plan:PersonalPlan?
    var facts:String?
    var requestedEdge:Int?
    var requestedFPS:Int?
    private static func path(_ id:String)->URL {
        let key = SHA256.hash(data:Data(id.utf8)).map { String(format:"%02x",$0) }.joined()
        return FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("CaptureNotes").appendingPathComponent(key)
    }
    static func read(_ id:String)->Self? {
        guard let data = try? Data(contentsOf:path(id)) else { return nil }
        return try? JSONDecoder().decode(Self.self,from:data)
    }
}
