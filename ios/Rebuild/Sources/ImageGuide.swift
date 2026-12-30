import UIKit
import Vision
enum ImageGuide {
    static func scaled(_ cg:CGImage,width:Int,height:Int)->CGImage? {
        let size = CGSize(width:width,height:height)
        let bounds = CGRect(origin:.zero,size:size)
        let k = max(size.width/CGFloat(cg.width),size.height/CGFloat(cg.height))
        var img = CIImage(cgImage:cg).transformed(by:CGAffineTransform(scaleX:k,y:k))
        img = img.transformed(by:CGAffineTransform(translationX:(size.width-img.extent.width)/2,y:(size.height-img.extent.height)/2))
        return StudioColor.context.createCGImage(img,from:bounds)
    }
    static func shift(_ a:CGImage,_ b:CGImage)->CGPoint? {
        guard let ref = scaled(a,width:180,height:240),let frame = scaled(b,width:180,height:240) else { return nil }
        let req = VNTranslationalImageRegistrationRequest(targetedCGImage:ref,options:[:])
        do { try VNImageRequestHandler(cgImage:frame,options:[:]).perform([req]) } catch { return nil }
        guard let match = req.results?.first as? VNImageTranslationAlignmentObservation else { return nil }
        let transform = match.alignmentTransform
        guard abs(transform.tx) < 60,abs(transform.ty) < 80,
              let lhs = PanoStore.rgbaBytes(ref),let rhs = PanoStore.rgbaBytes(frame) else { return nil }
        // Check the correspondence before telling a user they are lined up.
        var score = 0.0, energy = 0.0, other = 0.0
        for y in stride(from:4,to:236,by:4) {
            for x in stride(from:4,to:176,by:4) {
                let xx = x+Int(transform.tx.rounded()),yy = y-Int(transform.ty.rounded())
                if xx < 4 || yy < 4 || xx >= 176 || yy >= 236 { continue }
                let i = (y*180+x)*4+1,j = (yy*180+xx)*4+1
                let u = Double(lhs[i])-Double(lhs[i-12])
                let v = Double(rhs[j])-Double(rhs[j-12])
                score += u*v; energy += u*u; other += v*v
            }
        }
        guard score > 0.15*sqrt(energy*other),energy > 1000 else { return nil }
        return CGPoint(x:transform.tx/180,y:transform.ty/240)
    }
    static func sharpness(_ cg:CGImage)->Double {
        guard let image = scaled(cg,width:180,height:240),let bytes = PanoStore.rgbaBytes(image) else { return 0 }
        var sum = 0.0
        for i in stride(from:724,to:bytes.count-724,by:12) {
            let h = abs(Int(bytes[i+4])+Int(bytes[i-4])-2*Int(bytes[i]))
            let v = abs(Int(bytes[i+720])+Int(bytes[i-720])-2*Int(bytes[i]))
            sum += Double(h+v)
        }
        return sum*12/Double(bytes.count)
    }
}
