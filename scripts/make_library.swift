// Makes photos, videos and a Live Photo to fill a simulated iPhone's library with.
// Usage: make_library <folder> <first number> <photos> [videos]
import AVFoundation
import CoreLocation
import Foundation
import ImageIO
import UniformTypeIdentifiers

let out = URL(fileURLWithPath: CommandLine.arguments[1])
let first = Int(CommandLine.arguments[2])!, count = Int(CommandLine.arguments[3])!
let withVideos = CommandLine.arguments.count > 4
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func picture(_ seed: Int, _ width: Int, _ height: Int) -> CGImage {
    var random = SystemRandomNumberGenerator()
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    for n in stride(from: 0, to: pixels.count, by: 8) {
        let r = random.next()
        for k in 0..<8 { pixels[n + k] = UInt8((r >> UInt64(k * 8)) & 0xff) }
    }
    let data = CGDataProvider(data: Data(pixels) as CFData)!
    return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
}

let stamp = DateFormatter()
stamp.dateFormat = "yyyy:MM:dd HH:mm:ss"
stamp.locale = Locale(identifier: "en_US_POSIX")

func save(_ image: CGImage, _ name: String, _ type: UTType, date: Date?, place: (Double, Double)? = nil, live: String? = nil) {
    var info: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.6]
    if let date { info[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifDateTimeOriginal: stamp.string(from: date)] }
    if let place {
        info[kCGImagePropertyGPSDictionary] = [kCGImagePropertyGPSLatitude: place.0, kCGImagePropertyGPSLatitudeRef: "N",
                                              kCGImagePropertyGPSLongitude: place.1, kCGImagePropertyGPSLongitudeRef: "E"]
    }
    if let live { info[kCGImagePropertyMakerAppleDictionary] = ["17": live] }
    let target = CGImageDestinationCreateWithURL(out.appendingPathComponent(name) as CFURL, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(target, image, info as CFDictionary)
    guard CGImageDestinationFinalize(target) else { fatalError("could not write \(name)") }
}

func video(_ name: String, width: Int, height: Int, seconds: Int, date: Date, live: String? = nil, marked: Bool = true) async throws {
    let url = out.appendingPathComponent(name)
    try? FileManager.default.removeItem(at: url)
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    func item(_ id: AVMetadataIdentifier, _ value: String) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = id
        item.value = value as NSString
        item.dataType = kCMMetadataBaseDataType_UTF8 as String
        return item
    }
    writer.metadata = [item(.quickTimeMetadataCreationDate, ISO8601DateFormatter().string(from: date))] + (live.map { [item(.quickTimeMetadataContentIdentifier, $0)] } ?? [])
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height])
    let frames = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height])
    writer.add(input)
    var still: AVAssetWriterInputMetadataAdaptor?
    if live != nil, marked {
        let spec: [String: Any] = [kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier as String: "mdta/com.apple.quicktime.still-image-time",
                                   kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType as String: kCMMetadataBaseDataType_SInt8 as String]
        var format: CMFormatDescription?
        CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: nil, metadataType: kCMMetadataFormatType_Boxed, metadataSpecifications: [spec] as CFArray, formatDescriptionOut: &format)
        let track = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: format)
        writer.add(track)
        still = AVAssetWriterInputMetadataAdaptor(assetWriterInput: track)
    }
    guard writer.startWriting() else { throw writer.error! }
    writer.startSession(atSourceTime: .zero)
    if let still {
        let mark = AVMutableMetadataItem()
        mark.identifier = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.still-image-time")
        mark.value = 0 as NSNumber
        mark.dataType = kCMMetadataBaseDataType_SInt8 as String
        still.append(AVTimedMetadataGroup(items: [mark], timeRange: CMTimeRange(start: CMTime(value: 1, timescale: 10), duration: CMTime(value: 1, timescale: 100))))
        still.assetWriterInput.markAsFinished()
    }
    let rate = seconds > 10 ? 2 : 10
    for n in 0..<(seconds * rate) {
        // After a failure the input is never ready again.
        let patience = Date().addingTimeInterval(30)
        while !input.isReadyForMoreMediaData {
            if writer.status == .failed { throw writer.error! }
            if Date() > patience { throw NSError(domain: "\(name) stopped at frame \(n)", code: writer.status.rawValue) }
            try await Task.sleep(nanoseconds: 2_000_000)
        }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, frames.pixelBufferPool!, &buffer)
        CVPixelBufferLockBaseAddress(buffer!, [])
        memset(CVPixelBufferGetBaseAddress(buffer!)!, Int32(n * 7 % 256), CVPixelBufferGetDataSize(buffer!))
        CVPixelBufferUnlockBaseAddress(buffer!, [])
        frames.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: CMTimeScale(rate)))
    }
    input.markAsFinished()
    await writer.finishWriting()
    if writer.status != .completed { throw writer.error! }
}

func day(_ n: Int) -> Date { Date(timeIntervalSince1970: 1_450_000_000 + Double(n) * 2_345_678) }

Task {
    do {
        for n in first..<(first + count) {
            if n % 12 == 5 {
                save(picture(n, 390, 844), String(format: "IMG_%04d.PNG", n), .png, date: nil)      // a screenshot knows no date
            } else {
                save(picture(n, 1200, 900), String(format: "IMG_%04d.JPG", n), .jpeg, date: day(n), place: n % 5 == 0 ? (31.34 + Double(n) / 1000, 34.30) : nil)
            }
        }
        if withVideos {
            try await video("IMG_7001.MOV", width: 640, height: 480, seconds: 3, date: day(20))
            try await video("IMG_7002.MOV", width: 3840, height: 2160, seconds: 60, date: day(33))
            let id = UUID().uuidString
            save(picture(1, 1200, 900), "IMG_7003.JPG", .jpeg, date: day(41), live: id)
            do { try await video("IMG_7003.MOV", width: 1200, height: 900, seconds: 2, date: day(41), live: id) } catch {
                print("the Live Photo needs a second try: \(error)")
                try await video("IMG_7003.MOV", width: 1200, height: 900, seconds: 2, date: day(41), live: id, marked: false)
            }
        }
        print("made \(count) photos\(withVideos ? ", two videos and a Live Photo" : "") in \(out.path)")
        exit(0)
    } catch { print("FAILED \(error)"); exit(1) }
}
dispatchMain()
