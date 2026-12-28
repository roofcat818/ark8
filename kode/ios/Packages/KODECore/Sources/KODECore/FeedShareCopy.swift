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
