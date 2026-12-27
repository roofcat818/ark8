import CoreImage
import CoreMedia
import Foundation
import ReplayKit
import UIKit

final class SampleHandler: RPBroadcastSampleHandler {
    private let context = CIContext(options: [.useSoftwareRenderer: true])
    private var lastWrite: TimeInterval = 0
    private var sequence = 0

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        writeFlag(active: true)
    }

    override func broadcastPaused() {
        writeFlag(active: false)
    }

    override func broadcastResumed() {
        writeFlag(active: true)
    }

    override func broadcastFinished() {
        writeFlag(active: false)
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }
        let now = Date().timeIntervalSince1970
        guard now - lastWrite >= (1.0 / 15.0) else { return }
        lastWrite = now
        guard let pixel = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let image = CIImage(cvPixelBuffer: pixel)
        let scale = min(1, 720 / max(image.extent.width, 1))
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = context.createCGImage(scaled, from: scaled.extent),
              let jpeg = UIImage(cgImage: cg).jpegData(compressionQuality: 0.45),
              let url = frameURL() else { return }
        sequence += 1
        try? jpeg.write(to: url, options: .atomic)
        if let seqURL = sequenceURL() {
            try? "\(sequence)".write(to: seqURL, atomically: true, encoding: .utf8)
        }
    }

    private func container() -> URL? {
        let group = Bundle.main.object(forInfoDictionaryKey: "KODEAppGroup") as? String ?? "group.app.kode.messenger.R2LHCCP78B"
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }

    private func frameURL() -> URL? {
        container()?.appendingPathComponent("kode-screen.jpg")
    }

    private func sequenceURL() -> URL? {
        container()?.appendingPathComponent("kode-screen.seq")
    }

    private func writeFlag(active: Bool) {
        guard let url = container()?.appendingPathComponent("kode-screen.active") else { return }
        try? (active ? "1" : "0").write(to: url, atomically: true, encoding: .utf8)
    }
}
