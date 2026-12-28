import Foundation

// ESP image header, first segment header and esp_app_desc_t.
// Format/target validation only; this does not authenticate the publisher.
enum FirmwareImage {
    static let minimumSize = 1024
    static let maximumSize = 3 * 1024 * 1024
    static let maxHexChunk = 2048
    static let maxBase64Chunk = 3072
    private static let hexAlphabet = Array("0123456789abcdef".utf8)
    static func encodeChunk(_ data:Data,base64:Bool) -> String {
        if base64 {return data.base64EncodedString()}
        // Avoid thousands of String(format:) conversions per second.
        var encoded=[UInt8]();encoded.reserveCapacity(data.count*2)
        for byte in data {encoded.append(hexAlphabet[Int(byte >> 4)]);encoded.append(hexAlphabet[Int(byte & 15)])}
        return String(decoding:encoded,as:UTF8.self)
    }
    static func chunkCapacity(wifi:Bool,fastChunks:Bool,supportsBase64:Bool) -> Int {
        if fastChunks && supportsBase64 {return maxBase64Chunk}
        return wifi || fastChunks ? maxHexChunk : 512
    }
    static func packet(_ chunk:Data,offset:Int,base64:Bool)->[String:Any] {
        var result:[String:Any]=["type":"ota_chunk","offset":offset,"data":encodeChunk(chunk,base64:base64)]
        if base64 {result["encoding"]="base64"}
        return result
    }
    static func isESP32S3Application(_ data: Data) -> Bool {
        guard (minimumSize...maximumSize).contains(data.count) else { return false }
        let h = Array(data.prefix(36))
        return h[0] == 0xE9 && (1...16).contains(h[1]) &&
            h[12] == 0x09 && h[13] == 0 &&
            Array(h[32..<36]) == [0x32, 0x54, 0xCD, 0xAB]
    }
}
