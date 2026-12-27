import Foundation
import UIKit
import ImageIO
import CoreImage
import AVFoundation
import KODECore


enum QRRenderer {
    static func image(from string: String, scale: CGFloat = 8) -> UIImage? {
        let data = Data(string.utf8)
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let transformed = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let context = CIContext()
        guard let cg = context.createCGImage(transformed, from: transformed.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

enum MediaSanitizer {
    static func stripEXIF(from imageData: Data) -> Data {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let type = CGImageSourceGetType(source) else { return imageData }
        let destData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(destData, type, 1, nil) else { return imageData }
        let props: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [:],
            kCGImagePropertyGPSDictionary: [:],
            kCGImagePropertyTIFFDictionary: [:],
        ]
        CGImageDestinationAddImageFromSource(dest, source, 0, props as CFDictionary)
        CGImageDestinationFinalize(dest)
        return destData as Data
    }

    static func squareThumbnail(from imageData: Data, side: CGFloat) -> Data? {
        guard let image = UIImage(data: imageData) else { return nil }
        let length = min(image.size.width, image.size.height)
        let origin = CGPoint(x: (image.size.width - length) / 2, y: (image.size.height - length) / 2)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        let cropped = renderer.image { _ in
            image.draw(in: CGRect(
                x: -origin.x * side / length,
                y: -origin.y * side / length,
                width: image.size.width * side / length,
                height: image.size.height * side / length
            ))
        }
        guard let jpeg = cropped.jpegData(compressionQuality: 0.62) else { return nil }
        return stripEXIF(from: jpeg)
    }

    /// Downscales and recompresses a feed photo so the sealed R2 object stays under the Worker limit.
    static func feedJPEG(from imageData: Data, maxSide: CGFloat = 1280, maxBytes: Int = 650_000) -> Data? {
        guard let image = UIImage(data: imageData) else { return nil }
        let longest = max(image.size.width, image.size.height)
        let scale = longest > maxSide ? maxSide / longest : 1
        let size = CGSize(width: max(1, floor(image.size.width * scale)), height: max(1, floor(image.size.height * scale)))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        var quality: CGFloat = 0.74
        var jpeg = rendered.jpegData(compressionQuality: quality)
        while let data = jpeg, data.count > maxBytes, quality > 0.38 {
            quality -= 0.08
            jpeg = rendered.jpegData(compressionQuality: quality)
        }
        guard let jpeg else { return nil }
        return stripEXIF(from: jpeg)
    }

    /// Burns story overlay text into the photo before E2EE upload.
    static func storyJPEG(from imageData: Data, overlay: String) -> Data? {
        guard let image = UIImage(data: imageData) else { return nil }
        let trimmed = overlay.trimmingCharacters(in: .whitespacesAndNewlines)
        let rendered: UIImage
        if trimmed.isEmpty {
            rendered = image
        } else {
            let size = image.size
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = image.scale
            format.opaque = true
            rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = .center
                let font = UIFont.systemFont(ofSize: max(28, size.width * 0.07), weight: .semibold)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: UIColor.white,
                    .paragraphStyle: paragraph,
                    .strokeColor: UIColor.black.withAlphaComponent(0.45),
                    .strokeWidth: -2,
                ]
                let text = trimmed as NSString
                let maxWidth = size.width * 0.86
                let bound = text.boundingRect(
                    with: CGSize(width: maxWidth, height: size.height * 0.5),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attrs,
                    context: nil
                )
                let layout = StoryOverlayLayout.frame(
                    imageWidth: Double(size.width),
                    imageHeight: Double(size.height),
                    textWidth: Double(ceil(bound.width)),
                    textHeight: Double(ceil(bound.height))
                )
                text.draw(
                    in: CGRect(x: layout.x, y: layout.y, width: layout.width, height: layout.height),
                    withAttributes: attrs
                )
            }
        }
        guard let jpeg = rendered.jpegData(compressionQuality: 0.86) else { return nil }
        return stripEXIF(from: jpeg)
    }
}

final class QRScannerController: NSObject, AVCaptureMetadataOutputObjectsDelegate {
    let session = AVCaptureSession()
    var onCode: ((String) -> Void)?

    func configure() {
        session.beginConfiguration()
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        if session.canAddOutput(output) {
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
            output.metadataObjectTypes = [.qr]
        }
        session.commitConfiguration()
    }

    func start() {
        if !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { self.session.startRunning() }
        }
    }

    func stop() {
        if session.isRunning { session.stopRunning() }
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = object.stringValue else { return }
        onCode?(value)
    }
}
