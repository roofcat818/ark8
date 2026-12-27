import AVFoundation
import AVKit
import CoreImage
import SwiftUI
import UIKit

/// Front-camera capture for optional in-call video. Frames stay in RAM and are sealed by CallRelay.
final class CallCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    var onJPEG: ((Data) -> Void)?
    private let output = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "app.kode.call-camera")
    private var lastSent = Date.distantPast
    private var configured = false
    private var front = true

    func flip() {
        front.toggle()
        queue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            for input in self.session.inputs { self.session.removeInput(input) }
            let position: AVCaptureDevice.Position = self.front ? .front : .back
            if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
               let input = try? AVCaptureDeviceInput(device: device),
               self.session.canAddInput(input) {
                self.session.addInput(input)
            }
            if let connection = self.output.connection(with: .video), connection.isVideoMirroringSupported {
                connection.isVideoMirrored = self.front
            }
            self.session.commitConfiguration()
        }
    }

    func start() throws {
        if !configured { try configure() }
        if !session.isRunning {
            queue.async { self.session.startRunning() }
        }
    }

    func stop() {
        onJPEG = nil
        queue.async { [session] in
            if session.isRunning { session.stopRunning() }
        }
    }

    private func configure() throws {
        session.beginConfiguration()
        session.sessionPreset = .vga640x480
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            throw NSError(domain: "KODECall", code: 3, userInfo: [NSLocalizedDescriptionKey: "Ön kamera açılamadı"])
        }
        session.addInput(input)
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(output) { session.addOutput(output) }
        if let connection = output.connection(with: .video), connection.isVideoOrientationSupported {
            connection.videoOrientation = .portrait
            if connection.isVideoMirroringSupported { connection.isVideoMirrored = true }
        }
        session.commitConfiguration()
        configured = true
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let now = Date()
        guard now.timeIntervalSince(lastSent) >= 0.11 else { return }
        lastSent = now
        guard let image = Self.image(from: sampleBuffer),
              let jpeg = Self.compactJPEG(image) else { return }
        onJPEG?(jpeg)
    }

    private static func image(from sampleBuffer: CMSampleBuffer) -> UIImage? {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return nil }
        let ci = CIImage(cvPixelBuffer: buffer)
        let context = CIContext(options: [.useSoftwareRenderer: false])
        guard let cg = context.createCGImage(ci, from: ci.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    private static func compactJPEG(_ image: UIImage) -> Data? {
        let maxWidth: CGFloat = 320
        let scale = min(1, maxWidth / max(image.size.width, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        let scaled = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        var quality: CGFloat = 0.45
        var data = scaled.jpegData(compressionQuality: quality)
        while let current = data, current.count > 28_000, quality > 0.42 {
            quality -= 0.03
            data = scaled.jpegData(compressionQuality: quality)
        }
        guard let data, data.count <= 48_000 else { return nil }
        return data
    }
}

struct CallCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.preview.session = session
        view.preview.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.preview.session = session
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

struct AudioRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.prioritizesVideoDevices = false
        view.tintColor = .white
        view.activeTintColor = .white
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
