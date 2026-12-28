import Foundation

/// Approved Feed sharing copy. Keep spelling exactly as shown in the UI.
public enum FeedShareCopy {
    public static let sheetTitle = "Paylaş"
    public static let postOption = "Gönderi · 24 saat sonra silinir"
    public static let storyOption = "Hikâye · 12 saat sonra silinir"
    public static let friendsOnly = "Yalnızca arkadaşların görür"
    public static let newPostTitle = "Yeni gönderi"
    public static let cancel = "Vazgeç"
    public static let share = "Paylaş"
    public static let photo = "Fotoğraf"
    public static let camera = "Kamera"
    public static let postTTL = "24 saat sonra silinir"
    public static let storyTTL = "12 saat sonra silinir"
    public static let storyTitle = "Hikâye"
    public static let overlayPlaceholder = "Aa"
    public static let chooseKind = "Ne paylaşmak istersin?"
    public static let storyCard = "Hikâye"
    public static let postCard = "Gönderi"
    public static let storyCardDetail = "12 saat sonra silinir"
    public static let postCardDetail = "24 saat · yalnızca arkadaşların"
    public static let audienceTitle = "Hikâyeyi kimler görsün?"
    public static let audienceFriends = "Kişilerim"
    public static let audienceFriendsDetail = "Uçtan uca şifreli, yalnızca arkadaşların"
    public static let audienceWorld = "KODE World"
    public static let audienceWorldDetail = "Tüm KODE kullanıcılarına açık"
}

public enum StoryOverlayLayout {
    public static func frame(
        imageWidth: Double,
        imageHeight: Double,
        textWidth: Double,
        textHeight: Double
    ) -> (x: Double, y: Double, width: Double, height: Double) {
        let width = min(max(textWidth, 0), imageWidth * 0.86)
        let height = min(max(textHeight, 0), imageHeight * 0.5)
        return ((imageWidth - width) / 2, imageHeight * 0.42, width, height)
    }
}


/// Aspect choices on the "Yeni gönderi" photo. Raw values are the button titles.
public enum PostPhotoRatio: String, CaseIterable, Identifiable, Sendable {
    case square = "1:1"
    case portrait = "4:5"
    case original = "Orijinal"

    public var id: String { rawValue }
    public var title: String { rawValue }

    /// Target width / height. nil keeps the photo's own aspect.
    public var aspect: Double? {
        switch self {
        case .square: return 1
        case .portrait: return 4.0 / 5.0
        case .original: return nil
        }
    }
}

public struct PostPhotoCropRect: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// Center-crop geometry shared by the post preview and the published JPEG,
/// so what the user sees is exactly what gets uploaded.
public enum PostPhotoCrop {
    /// Largest rect with the ratio's aspect that fits inside the image.
    /// `focusX`/`focusY` (0...1) slide the rect along whichever axis overflows; 0.5 is centered.
    /// Sizes are in the upright (orientation-applied) image's coordinate space.
    public static func rect(
        imageWidth: Double,
        imageHeight: Double,
        ratio: PostPhotoRatio,
        focusX: Double = 0.5,
        focusY: Double = 0.5
    ) -> PostPhotoCropRect {
        let w = max(imageWidth, 1)
        let h = max(imageHeight, 1)
        guard let aspect = ratio.aspect, aspect > 0, w.isFinite, h.isFinite else {
            return PostPhotoCropRect(x: 0, y: 0, width: w, height: h)
        }
        var cropW = w
        var cropH = h
        if w / h > aspect {
            cropW = h * aspect
        } else {
            cropH = w / aspect
        }
        cropW = min(cropW, w)
        cropH = min(cropH, h)
        let fx = clampFocus(focusX)
        let fy = clampFocus(focusY)
        return PostPhotoCropRect(
            x: (w - cropW) * fx,
            y: (h - cropH) * fy,
            width: cropW,
            height: cropH
        )
    }

    /// True when the ratio cuts away part of the photo, so dragging can reframe it.
    public static func canReframe(imageWidth: Double, imageHeight: Double, ratio: PostPhotoRatio) -> Bool {
        let r = rect(imageWidth: imageWidth, imageHeight: imageHeight, ratio: ratio)
        return (imageWidth - r.width) > 0.5 || (imageHeight - r.height) > 0.5
    }

    /// New focus after dragging the photo by `translation` view points inside a preview
    /// that shows the crop at `previewScale` view points per image point.
    /// Dragging the photo right reveals its left side, so the focus moves left.
    public static func focus(
        afterDraggingFrom start: (x: Double, y: Double),
        translation: (x: Double, y: Double),
        imageWidth: Double,
        imageHeight: Double,
        ratio: PostPhotoRatio,
        previewScale: Double
    ) -> (x: Double, y: Double) {
        let r = rect(imageWidth: imageWidth, imageHeight: imageHeight, ratio: ratio)
        let overflowX = max(imageWidth - r.width, 0)
        let overflowY = max(imageHeight - r.height, 0)
        let scale = previewScale > 0 && previewScale.isFinite ? previewScale : 1
        var fx = clampFocus(start.x)
        var fy = clampFocus(start.y)
        if overflowX > 0.5 {
            fx = clampFocus(fx - translation.x / scale / overflowX)
        }
        if overflowY > 0.5 {
            fy = clampFocus(fy - translation.y / scale / overflowY)
        }
        return (fx, fy)
    }

    private static func clampFocus(_ value: Double) -> Double {
        guard value.isFinite else { return 0.5 }
        return min(1, max(0, value))
    }
}
