import Foundation
@main struct FirmwareImageTests {
    static func main() {
        precondition(FirmwareImage.encodeChunk(Data([0,1,16,254,255]),base64:false)=="000110feff")
        precondition(FirmwareImage.chunkCapacity(wifi:false,fastChunks:false,supportsBase64:false)==512)
        precondition(FirmwareImage.chunkCapacity(wifi:false,fastChunks:true,supportsBase64:false)==2048)
        precondition(FirmwareImage.chunkCapacity(wifi:false,fastChunks:true,supportsBase64:true)==3072)
        precondition(FirmwareImage.chunkCapacity(wifi:true,fastChunks:true,supportsBase64:true)==3072)
        // 0xff creates a worst-case Base64 string of slashes; USB's serializer
        // must not escape them, keeping the complete frame within the old limit.
        for n in [1,2,3,2048,3071,3072] {
            let bytes=Data(repeating:0xff,count:n)
            var packet=FirmwareImage.packet(bytes,offset:3*1024*1024-n,base64:true);packet["v"]=1
            let wire=try! JSONSerialization.data(withJSONObject:packet,options:[.withoutEscapingSlashes])
            precondition(wire.count<4607)
            let decoded=try! JSONSerialization.jsonObject(with:wire) as! [String:Any]
            precondition(decoded["encoding"] as? String=="base64")
            precondition(Data(base64Encoded:decoded["data"] as! String)==bytes)
        }
        let legacy=FirmwareImage.packet(Data(repeating:0xab,count:2048),offset:2048,base64:false)
        precondition(legacy["encoding"]==nil)
        precondition((legacy["data"] as! String).count==4096)
        var image = Data(repeating: 0, count: 2048)
        image[0] = 0xE9; image[1] = 4; image[12] = 9
        image.replaceSubrange(32..<36, with: [0x32, 0x54, 0xCD, 0xAB] as [UInt8])
        precondition(FirmwareImage.isESP32S3Application(image))
        var wrongChip = image; wrongChip[12] = 0
        precondition(!FirmwareImage.isESP32S3Application(wrongChip))
        var bootloader = image; bootloader[32] = 0
        precondition(!FirmwareImage.isESP32S3Application(bootloader))
        var invalid = image; invalid[0] = 0
        precondition(!FirmwareImage.isESP32S3Application(invalid))
        precondition(!FirmwareImage.isESP32S3Application(Data(repeating: 0, count: 36)))
        precondition(!FirmwareImage.isESP32S3Application(Data(repeating: 0, count: FirmwareImage.maximumSize+1)))
    }
}
