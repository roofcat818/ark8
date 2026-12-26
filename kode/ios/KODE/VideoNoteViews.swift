import SwiftUI
import AVFoundation
import UIKit
import CoreImage
import KODECore

enum VideoNoteCapture {
    static let maxDuration: TimeInterval = 10
    static let side: CGFloat = 360

    static func compress(_ url: URL) async -> Data? {
        if let compact = await exportSquare(url) { return compact }
        let asset = AVURLAsset(url: url)
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetMediumQuality) else {
            return try? Data(contentsOf: url)
        }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("kode-video-\(UUID().uuidString).mp4")
        export.outputURL = out
        export.outputFileType = .mp4
        export.shouldOptimizeForNetworkUse = true
        await export.export()
        let data = try? Data(contentsOf: out)
        try? FileManager.default.removeItem(at: out)
        return data
    }

    private static func exportSquare(_ url: URL) async -> Data? {
        let asset = AVURLAsset(url: url)
        guard let videoTrack = try? await asset.loadTracks(withMediaType: .video).first else { return nil }
        let reader: AVAssetReader
        do { reader = try AVAssetReader(asset: asset) } catch { return nil }
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("kode-video-\(UUID().uuidString).mp4")
        guard let writer = try? AVAssetWriter(outputURL: outputURL, fileType: .mp4) else { return nil }

        let videoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        videoOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(videoOutput) else { return nil }
        reader.add(videoOutput)

        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(side),
            AVVideoHeightKey: Int(side),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 420_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264BaselineAutoLevel,
                AVVideoMaxKeyFrameIntervalKey: 30,
            ],
        ])
        videoInput.expectsMediaDataInRealTime = false
        let transform = (try? await videoTrack.load(.preferredTransform)) ?? .identity
        videoInput.transform = transform
        guard writer.canAdd(videoInput) else { return nil }
        writer.add(videoInput)

        var audioInput: AVAssetWriterInput?
        var audioOutput: AVAssetReaderTrackOutput?
        if let audioTrack = try? await asset.loadTracks(withMediaType: .audio).first {
            let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
            ])
            if reader.canAdd(output) {
                reader.add(output)
                audioOutput = output
                let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 1,
                    AVEncoderBitRateKey: 48_000,
                ])
                input.expectsMediaDataInRealTime = false
                if writer.canAdd(input) {
                    writer.add(input)
                    audioInput = input
                }
            }
        }

        guard reader.startReading(), writer.startWriting() else { return nil }
        writer.startSession(atSourceTime: .zero)

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let group = DispatchGroup()
            group.enter()
            videoInput.requestMediaDataWhenReady(on: DispatchQueue(label: "kode.video.writer")) {
                while videoInput.isReadyForMoreMediaData {
                    guard let sample = videoOutput.copyNextSampleBuffer() else {
                        videoInput.markAsFinished()
                        group.leave()
                        return
                    }
                    if let cropped = squareSample(sample) {
                        videoInput.append(cropped)
                    }
                }
            }
            if let audioInput, let audioOutput {
                group.enter()
                audioInput.requestMediaDataWhenReady(on: DispatchQueue(label: "kode.audio.writer")) {
                    while audioInput.isReadyForMoreMediaData {
                        guard let sample = audioOutput.copyNextSampleBuffer() else {
                            audioInput.markAsFinished()
                            group.leave()
                            return
                        }
                        audioInput.append(sample)
                    }
                }
            }
            group.notify(queue: .global()) {
                writer.finishWriting {
                    continuation.resume()
                }
            }
        }

        let data = writer.status == .completed ? try? Data(contentsOf: outputURL) : nil
        try? FileManager.default.removeItem(at: outputURL)
        return data
    }

    private static func squareSample(_ sample: CMSampleBuffer) -> CMSampleBuffer? {
        guard let source = CMSampleBufferGetImageBuffer(sample) else { return sample }
        let width = CVPixelBufferGetWidth(source)
        let height = CVPixelBufferGetHeight(source)
        let sidePx = min(width, height)
        let originX = (width - sidePx) / 2
        let originY = (height - sidePx) / 2
        var target: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
        ]
        CVPixelBufferCreate(kCFAllocatorDefault, Int(side), Int(side), kCVPixelFormatType_32BGRA, attrs as CFDictionary, &target)
        guard let target else { return nil }
        let image = CIImage(cvPixelBuffer: source)
            .cropped(to: CGRect(x: originX, y: originY, width: sidePx, height: sidePx))
            .transformed(by: CGAffineTransform(scaleX: side / CGFloat(sidePx), y: side / CGFloat(sidePx)))
            .transformed(by: CGAffineTransform(translationX: -CGFloat(originX) * side / CGFloat(sidePx), y: -CGFloat(originY) * side / CGFloat(sidePx)))
        CIContext().render(image, to: target)
        var format: CMFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: target, formatDescriptionOut: &format)
        guard let format else { return nil }
        var timing = CMSampleTimingInfo(
            duration: CMSampleBufferGetDuration(sample),
            presentationTimeStamp: CMSampleBufferGetPresentationTimeStamp(sample),
            decodeTimeStamp: CMSampleBufferGetDecodeTimeStamp(sample)
        )
        var out: CMSampleBuffer?
        CMSampleBufferCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: target,
            dataReady: true,
            makeDataReadyCallback: nil,
            refcon: nil,
            formatDescription: format,
            sampleTiming: &timing,
            sampleBufferOut: &out
        )
        return out
    }
}

final class VideoNoteRecorder: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate {
    @Published var isRecording = false
    @Published var elapsed: TimeInterval = 0
    @Published var usingFront = true
    let session = AVCaptureSession()
    private let movie = AVCaptureMovieFileOutput()
    private var startedAt: Date?
    private var timer: Timer?
    private var finish: ((URL?) -> Void)?

    func startSession() {
        guard session.inputs.isEmpty else {
            if !session.isRunning { session.startRunning() }
            return
        }
        session.beginConfiguration()
        session.sessionPreset = .vga640x480
        attachCamera(front: usingFront)
        if let mic = AVCaptureDevice.default(for: .audio),
           let input = try? AVCaptureDeviceInput(device: mic),
           session.canAddInput(input) {
            session.addInput(input)
        }
        if session.canAddOutput(movie) { session.addOutput(movie) }
        movie.maxRecordedDuration = CMTime(seconds: VideoNoteCapture.maxDuration, preferredTimescale: 600)
        session.commitConfiguration()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.session.startRunning()
        }
    }

    func stopSession() {
        timer?.invalidate()
        if movie.isRecording { movie.stopRecording() }
        if session.isRunning { session.stopRunning() }
    }

    func flip() {
        usingFront.toggle()
        session.beginConfiguration()
        session.inputs.compactMap { $0 as? AVCaptureDeviceInput }
            .filter { $0.device.hasMediaType(.video) }
            .forEach { session.removeInput($0) }
        attachCamera(front: usingFront)
        session.commitConfiguration()
    }

    func startRecording(onFinish: @escaping (URL?) -> Void) {
        finish = onFinish
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kode-note-\(UUID().uuidString).mov")
        movie.startRecording(to: url, recordingDelegate: self)
        startedAt = Date()
        isRecording = true
        elapsed = 0
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self, let startedAt = self.startedAt else { return }
            self.elapsed = Date().timeIntervalSince(startedAt)
            if self.elapsed >= VideoNoteCapture.maxDuration {
                self.stopRecording()
            }
        }
    }

    func stopRecording() {
        timer?.invalidate()
        if movie.isRecording { movie.stopRecording() }
        isRecording = false
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        DispatchQueue.main.async {
            self.isRecording = false
            self.finish?(error == nil ? outputFileURL : nil)
            self.finish = nil
        }
    }

    private func attachCamera(front: Bool) {
        let position: AVCaptureDevice.Position = front ? .front : .back
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { return }
        session.addInput(input)
    }
}

struct VideoNoteCameraPreview: UIViewRepresentable {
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

struct VideoNoteRecorderSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let contact: Contact
    var replyTo: String?
    @StateObject private var recorder = VideoNoteRecorder()
    @State private var viewOnce = false
    @State private var pendingURL: URL?
    @State private var sending = false

    var body: some View {
        VStack(spacing: 18) {
            Text("Video not")
                .font(.headline)
            ZStack {
                VideoNoteCameraPreview(session: recorder.session)
                    .frame(width: 220, height: 220)
                    .clipShape(Circle())
                Circle()
                    .stroke(Color.white.opacity(0.18), lineWidth: 6)
                    .frame(width: 232, height: 232)
                Circle()
                    .trim(from: 0, to: min(1, recorder.elapsed / VideoNoteCapture.maxDuration))
                    .stroke(model.palette.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 232, height: 232)
            }
            Text(recorder.isRecording ? VoiceNoteFormat.durationLabel(recorder.elapsed) : "En fazla 10 saniye")
                .font(.caption)
                .foregroundStyle(model.palette.secondary)
            Toggle("Tek İzlenmelik (1 mühürlü)", isOn: $viewOnce)
                .padding(.horizontal, 24)
            HStack(spacing: 18) {
                Button("İptal") {
                    recorder.stopSession()
                    model.sendActivity(.idle, to: contact)
                    dismiss()
                }
                Button {
                    recorder.flip()
                } label: {
                    Image(systemName: "camera.rotate")
                }
                Button(recorder.isRecording ? "Durdur" : "Kaydet") {
                    if recorder.isRecording {
                        recorder.stopRecording()
                    } else {
                        model.sendActivity(.recordingVideo, to: contact)
                        recorder.startRecording { url in
                            pendingURL = url
                        }
                    }
                }
                .font(.headline)
                if pendingURL != nil {
                    Button("Gönder") { send() }
                        .disabled(sending)
                }
            }
        }
        .padding(24)
        .foregroundStyle(model.palette.text)
        .background(model.palette.background)
        .onAppear {
            viewOnce = model.settings.viewOnceDefault
            recorder.startSession()
        }
        .onDisappear {
            recorder.stopSession()
            model.sendActivity(.idle, to: contact)
        }
    }

    private func send() {
        guard let url = pendingURL else { return }
        sending = true
        Task {
            let data = await VideoNoteCapture.compress(url)
            await MainActor.run {
                if let data {
                    model.sendVideoNote(data, duration: recorder.elapsed, viewOnce: viewOnce, to: contact, replyTo: replyTo)
                }
                try? FileManager.default.removeItem(at: url)
                recorder.stopSession()
                dismiss()
            }
        }
    }
}

struct VideoNoteBubble: View {
    @EnvironmentObject var model: AppModel
    let message: ChatMessage
    var autoplay = false
    var onFinished: (() -> Void)? = nil
    @State private var player: AVPlayer?
    @State private var playing = false

    var body: some View {
        ZStack {
            if let player {
                VideoPlayerLayer(player: player)
            } else {
                Color(red: 0.06, green: 0.06, blue: 0.07)
                Image(systemName: "play.fill")
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 168, height: 168)
        .clipShape(Circle())
        .overlay(Circle().stroke(model.palette.accent.opacity(0.7), lineWidth: 2))
        .onTapGesture { toggle() }
        .onAppear {
            if autoplay { toggle() }
        }
        .onDisappear { player?.pause() }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { _ in
            playing = false
            onFinished?()
        }
    }

    private func toggle() {
        if player == nil, let file = message.mediaFile, let data = model.vault.readBlob(file) {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("play-\(message.id).mp4")
            try? data.write(to: url)
            player = AVPlayer(url: url)
        }
        guard let player else { return }
        if playing {
            player.pause()
            playing = false
        } else {
            player.seek(to: .zero)
            player.play()
            playing = true
        }
    }
}

struct VideoPlayerLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {
        uiView.playerLayer.player = player
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
