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

    static func branded(from string: String, scale: CGFloat = 10) -> UIImage? {
        guard let base = image(from: string, scale: scale), let cg = base.cgImage else { return nil }
        let size = CGSize(width: cg.width, height: cg.height)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            UIColor(red: 0.075, green: 0.106, blue: 0.161, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let emerald = UIColor(red: 0.133, green: 0.773, blue: 0.369, alpha: 1)
            guard let data = ctx.cgContext.data else {
                base.draw(in: CGRect(origin: .zero, size: size))
                return
            }
            _ = data
            UIColor.black.setFill()
            base.draw(in: CGRect(origin: .zero, size: size))
            ctx.cgContext.setBlendMode(.sourceIn)
            emerald.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let badge = min(size.width, size.height) * 0.22
            let rect = CGRect(x: (size.width - badge) / 2, y: (size.height - badge) / 2, width: badge, height: badge)
            UIColor(red: 0.075, green: 0.106, blue: 0.161, alpha: 1).setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: badge * 0.28).fill()
            let text = "K" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: badge * 0.52, weight: .bold),
                .foregroundColor: emerald,
            ]
            let textSize = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: rect.midX - textSize.width / 2, y: rect.midY - textSize.height / 2), withAttributes: attrs)
        }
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

    /// Downscales and recompresses an Alan icon so it stays well within SealedSender packet limits.
    static func alanIconJPEG(from imageData: Data, maxSide: CGFloat = 360, maxBytes: Int = InviteCardDisplay.maxAlanIconBytes) -> Data? {
        guard let image = UIImage(data: imageData) else { return nil }
        let sideSteps: [CGFloat] = [maxSide, 256, 192]
        let qualities: [CGFloat] = [0.76, 0.62, 0.48, 0.36]
        for sideLimit in sideSteps {
            let longest = max(image.size.width, image.size.height, 1)
            let scale = longest > sideLimit ? sideLimit / longest : 1
            let size = CGSize(
                width: max(1, floor(image.size.width * scale)),
                height: max(1, floor(image.size.height * scale))
            )
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = 1
            format.opaque = true
            let rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
            for quality in qualities {
                if let jpeg = rendered.jpegData(compressionQuality: quality) {
                    let stripped = stripEXIF(from: jpeg)
                    if stripped.count <= maxBytes {
                        return stripped
                    }
                }
            }
        }
        return nil
    }

    /// Crops the framed photo and burns the draggable text overlay into the JPEG.
    static func ghostJPEG(
        from imageData: Data,
        viewport: CGSize,
        scale: CGFloat,
        offset: CGSize,
        overlay: String,
        overlayColor: UIColor,
        overlayOffset: CGSize,
        overlayScale: CGFloat,
        overlayRotation: CGFloat
    ) -> Data? {
        guard let image = UIImage(data: imageData), viewport.width > 1, viewport.height > 1 else { return nil }
        let canvas = CGSize(width: 1080, height: 1440)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: canvas, format: format).image { _ in
            UIColor.black.setFill()
            UIRectFill(CGRect(origin: .zero, size: canvas))
            let fill = max(canvas.width / image.size.width, canvas.height / image.size.height) * scale
            let draw = CGSize(width: image.size.width * fill, height: image.size.height * fill)
            let origin = CGPoint(
                x: (canvas.width - draw.width) / 2 + offset.width * (canvas.width / viewport.width),
                y: (canvas.height - draw.height) / 2 + offset.height * (canvas.height / viewport.height)
            )
            image.draw(in: CGRect(origin: origin, size: draw))
            let text = overlay.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = .center
                let font = UIFont.systemFont(ofSize: max(28, 34 * overlayScale), weight: .semibold)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: overlayColor,
                    .paragraphStyle: paragraph,
                ]
                let ctx = UIGraphicsGetCurrentContext()
                ctx?.saveGState()
                ctx?.translateBy(
                    x: canvas.width / 2 + overlayOffset.width * (canvas.width / viewport.width),
                    y: canvas.height / 2 + overlayOffset.height * (canvas.height / viewport.height)
                )
                ctx?.rotate(by: overlayRotation)
                (text as NSString).draw(
                    in: CGRect(x: -canvas.width / 2 + 48, y: -70, width: canvas.width - 96, height: 180),
                    withAttributes: attrs
                )
                ctx?.restoreGState()
            }
        }
        guard let jpeg = rendered.jpegData(compressionQuality: 0.82) else { return nil }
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
