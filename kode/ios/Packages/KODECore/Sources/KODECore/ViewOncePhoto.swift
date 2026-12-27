import Foundation

/// Chat photos are always view-once. The image itself travels as an encrypted blob;
/// the pairwise envelope only carries the small pointer.
public struct ViewOncePhotoWire: Codable, Equatable, Sendable {
    public var mediaID: String
    public var key: Data
    public var caption: String

    public init(mediaID: String, key: Data, caption: String = "") {
        self.mediaID = mediaID
        self.key = key
        self.caption = caption
    }
}

public enum ViewOncePhoto {
    public static let bubbleLabel = "Fotoğraf · Tek görümlük"
    public static let openedLabel = "Açıldı"
    public static let maxSide: Double = 1600
    public static let jpegQuality: Double = 0.7
    public static let envelopeLimit = 65_536

    public static func canOpen(outgoing: Bool, opened: Bool, hasMedia: Bool) -> Bool {
        !outgoing && !opened && hasMedia
    }

    public static func label(opened: Bool) -> String {
        opened ? openedLabel : bubbleLabel
    }

    /// The sealed pointer must stay inside the relay envelope limit.
    public static func pointerFitsEnvelope(_ pointerBytes: Int) -> Bool {
        pointerBytes > 0 && pointerBytes + 256 < envelopeLimit
    }
}
