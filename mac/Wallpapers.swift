import Foundation
import AppKit
import CoreGraphics
import ImageIO
import CryptoKit

// Images are normalized once, stored in the user's profile, and transmitted in bounded chunks.
enum Wallpapers {
    static let width = 320, height = 240, byteCount = 320*240*2
    static func context() -> CGContext? {
        CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
    }
    static func importImage(_ url: URL, fill: Bool) -> Data? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL,nil), let image = CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:2048] as CFDictionary),let ctx=context(),image.width>0,image.height>0 else{return nil}
        let w=CGFloat(width),h=CGFloat(height),iw=CGFloat(image.width),ih=CGFloat(image.height)
        let scale=fill ? max(w/iw,h/ih):min(w/iw,h/ih)
        ctx.setFillColor(CGColor(gray:0,alpha:1));ctx.fill(CGRect(x:0,y:0,width:w,height:h));ctx.interpolationQuality = .high
        ctx.draw(image,in:CGRect(x:(w-iw*scale)/2,y:(h-ih*scale)/2,width:iw*scale,height:ih*scale))
        guard let normalized=ctx.makeImage() else{return nil}
        return NSBitmapImageRep(cgImage:normalized).representation(using:.png,properties:[:])
    }
    static func rgb(_ png: Data?, darken: Bool) -> Data? {
        guard let png,let image=NSImage(data:png),let cg=image.cgImage(forProposedRect:nil,context:nil,hints:nil),let ctx=context() else{return nil}
        ctx.draw(cg,in:CGRect(x:0,y:0,width:width,height:height))
        guard let p=ctx.data?.assumingMemoryBound(to:UInt8.self) else{return nil}
        var result=Data(capacity:byteCount)
        for i in 0..<(width*height) {
            let j=i*4, factor=darken ? 65:100
            let r=Int(p[j])*factor/100,g=Int(p[j+1])*factor/100,b=Int(p[j+2])*factor/100
            let px=(r>>3)<<11 | (g>>2)<<5 | (b>>3)
            result.append(UInt8(px&255));result.append(UInt8(px>>8))
        }
        return result
    }
    static func digest(_ data:Data?) -> String {data.map{LAN.hex(SHA256.hash(data:$0))} ?? ""}
}
struct PhotoTransfer {
    let slot:Int, digest:String, data:Data
    var expected=0, finishSent=false, last=Date()
}
