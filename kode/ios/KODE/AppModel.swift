import Foundation
import SwiftUI
import Combine
import LocalAuthentication
import UserNotifications
import UIKit
import AVFoundation
import ActivityKit
import CryptoKit
import KODECore
import WebRTC

@MainActor
final class AppModel: ObservableObject, RelayClientDelegate {
    @Published var onboarded = false
    @Published var locked = false
    @Published var switcherShield = false
    @Published var profile = ProfileState()
    @Published var settings = KODESettings()
    @Published var contacts: [Contact] = []
    @Published var messages: [ChatMessage] = []
    @Published var calls: [CallRecord] = []
    @Published var selectedTab = 0
    @Published var viewingAlanID: String?
    @Published var viewingAlanDetail = false
    @Published var scrollToTopTick = 0
    @Published var groups: [KodeGroup] = []
    @Published var alanlar: [KodeAlan] = []
    @Published var feedItems: [KodeFeedItem] = []
    @Published var regionBlocked = false
    @Published var groupRemoteVideoTracks: [RTCVideoTrack] = []
    @Published var groupRemoteVideoByIdentity: [String: RTCVideoTrack] = [:]
    @Published var alanMasaPresentation: AlanMasaPresentation = .orta
    @Published var masaSeatJoinedAt: [String: Date] = [:]
    @Published var masaPreferredSeat: Int?
    @Published var previewAlanMasaID: String?
    @Published var pinnedAlanIDs: [String] = UserDefaults.standard.stringArray(forKey: "kode.pinnedAlanIDs") ?? []
    var rosterSummaries: [String: (RosterSummary, Date)] = [:]
    @Published var demoRoomOccupancy: [String: RosterSummary] = [:]
    @Published var pinnedThreadMessages: [String: [String]] = [:]
    var feedKeys: [String: Data] = [:]
    var pendingFeedNotices: [FeedNotice] = []
    var historyRequestedAt: [String: Date] = [:]
    @Published var showNowPlaying = false
    @Published var showSpark = false
    @Published var showFeedCreateSheet = false
    @Published var showNewPost = false
    @Published var showStoryCreator = false
    @Published var storyAudienceWorld = false
    @Published var storyAudienceCloseFriends = false
    @Published var pinnedMessageIDs: [String: String] = [:]
    @Published var threadPolls: [String: KodePollState] = [:]
    @Published var closeFriendIDs: Set<String> = []
    var feedItemKeys: [String: Data] = [:]
    var pendingBackgroundPushEventID: String? = nil
    var pendingBackgroundPushKind: String? = nil
    @Published var showWorldViewer = false
    @Published var worldViewerStartAuthorID: String? = nil
    @Published var worldHubScopeKWorld = false
    @Published var showWorldRules = false
    @Published var worldRulesAccepted = UserDefaults.standard.bool(forKey: "kode.worldRulesAccepted")
    @Published var powerModeEnabled = UserDefaults.standard.bool(forKey: "kode.powerModeEnabled")
    @Published var worldStories: [WorldStory] = []
    @Published var worldCursor: String?
    @Published var worldLoading = false
    @Published var worldBlockedIDs: Set<String> = []
    @Published var showCallHistory = false
    @Published var showSettings = false
    @Published var showIdentity = false
    @Published var showProfileCard = false
    @Published var personCardContact: Contact?
    @Published var worldHubOpenStudio = false
    @Published var worldHubRequestedTab: String? = nil
    @Published var showWelcomeSparkReward = false
    @Published var showFeedActivity = false
    @Published var miniPlayer: FeedVideoCard?
    @Published var incomingBanner: IncomingBanner?
    @Published var emojiFX: EmojiEffect?
    @Published var emojiFXTrigger = 0
    @Published var callMuted = false
    @Published var callDeafened = false
    @Published var callSpeaker = false
    @Published var callBluetooth = false
    @Published var callAudioOutput: CallAudioOutput = .receiver
    @Published var callHeadsetAvailable = false
    @Published var callCameraOn = false
    @Published var callScreenOn = false
    @Published var screenShareStartedAt: Date?
    private var screenShareActivity: Activity<ScreenShareAttributes>?
    private var screenShareWatch: Timer?
    private var screenShareWatching = false
    var pendingVoIPCallID: String?
    var voipToken = ""
    var apnsToken = ""
    private var applyingCallKitEnd = false
    @Published var pendingAlanSettingsID: String?
    @Published var pendingSettingsRoute: String?
    @Published var remoteScreenShare = false
    @Published var remoteCallJPEG: Data?
    @Published var callPathStatus = ""
    @Published var remoteWebRTCVideo = false
    @Published var cameraDenied = false
    @Published var micDenied = false
    @Published var callConnectedAt: Date?
    @Published var showGIFDrawer = false
    @Published var activeChatID: String?
    @Published var pendingOpenChatID: String?
    @Published var pendingFeedQuote: FeedQuoteWire?
    @Published var sparkCount = 0
    /// Exact Spark balance in fifths of a point (KODE World Sparks add 1 fifth = 0,2 each).
    @Published var sparkBalanceFifths = 0
    @Published var ownedSparkItems: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "kode.ownedSparkItems") ?? [])
    @Published var questState: QuestStateSnapshot = .empty
    @Published var sparkHistory: [SparkHistoryEntry] = []
    @Published var sparkWishlist: [String] = UserDefaults.standard.stringArray(forKey: "kode.sparkWishlist") ?? []
    @Published var sparkEarnedTotal = 0
    @Published var sparkSpentTotal = 0
    @Published var disabledCharacterUpgrades: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "kode.disabledCharacterUpgrades") ?? [])
    @Published var sparkCatalog: [SparkStoreItem] = [
        SparkStoreItem(
            id: SparkStoreCatalog.mistikAvatarItemID,
            title: SparkCharacterID.mistik.displayName,
            detail: SparkCharacterID.mistik.bundleDetail,
            price: SparkStoreCatalog.mistikAvatarPrice
        ),
        SparkStoreItem(
            id: SparkStoreCatalog.dumanAvatarItemID,
            title: SparkCharacterID.duman.displayName,
            detail: SparkCharacterID.duman.bundleDetail,
            price: SparkStoreCatalog.dumanAvatarPrice
        ),
        SparkStoreItem(
            id: SparkStoreCatalog.peraAvatarItemID,
            title: SparkCharacterID.pera.displayName,
            detail: SparkCharacterID.pera.bundleDetail,
            price: SparkStoreCatalog.peraAvatarPrice
        ),
        SparkStoreItem(
            id: SparkStoreCatalog.kaptanAvatarItemID,
            title: SparkCharacterID.kaptan.displayName,
            detail: SparkCharacterID.kaptan.bundleDetail,
            price: SparkStoreCatalog.kaptanAvatarPrice
        ),
        SparkStoreItem(
            id: SparkStoreCatalog.yankiAvatarItemID,
            title: SparkCharacterID.yanki.displayName,
            detail: SparkCharacterID.yanki.bundleDetail,
            price: SparkStoreCatalog.yankiAvatarPrice
        ),
        SparkStoreItem(
            id: SparkStoreCatalog.sparkAvatarItemID,
            title: "Spark avatar",
            detail: "Animasyonlu profil ve kendi çerçevesi",
            price: SparkStoreCatalog.sparkAvatarPrice
        ),
    ]
    var memberAvatarFiles: [String: String] = UserDefaults.standard.dictionary(forKey: "kode.memberAvatarFiles") as? [String: String] ?? [:]
    var memberAvatarPreset: [String: String] = UserDefaults.standard.dictionary(forKey: "kode.memberAvatarPreset") as? [String: String] ?? [:]
    var memberAvatarFrame: [String: String] = UserDefaults.standard.dictionary(forKey: "kode.memberAvatarFrame") as? [String: String] ?? [:]
    @Published var sparkCollectTick = 0
    @Published var pendingOpenGroupID: String?
    @Published var pendingOpenAlanID: String?
    @Published var pendingOpenRoomID: String?
    @Published var callMinimized = false
    @Published var chatLastRead: [String: Date] = [:]
    @Published var pinnedChatIDs: [String] = []
    @Published var keptMessageIDs: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "kode.keptMessages") ?? [])
    @Published var seenStoryIDs: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "kode.seenStories") ?? [])
    @Published var playedEmojiFXIDs: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "kode.playedEmojiFX") ?? [])
    @Published var nudgeMutedChatIDs: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "kode.nudgeMutes") ?? [])
    @Published var pendingNudgeChatIDs: Set<String> = []
    @Published var nudgeBurst: NudgeBurstState?
    @Published var nudgeSentAt: [String: [Date]] = [:]
    @Published var mutedUntil: [String: Date] = [:]
    @Published var chatSearch = ""
    @Published var chatDrafts: [String: String] = UserDefaults.standard.dictionary(forKey: "kode.drafts") as? [String: String] ?? [:]
    @Published var feedLoading = false
    @Published var invite: InviteTicket?
    @Published var relayConnected = false
    @Published var relayGaveUp = false
    @Published var nudgeShake = false
    @Published var nudgeShakeTrigger = 0
    @Published var toast: String?
    @Published var reportTarget: String?
    @Published var showProblemReport = false
    @Published var activeCall: CallRecord?
    @Published var conversationChromeIDs: Set<String> = []
    var hidesTabBar: Bool {
        let chatPresented = selectedTab == 0 && (
            pendingOpenChatID.map { id in contacts.contains(where: { $0.id == id }) } == true
            || pendingOpenGroupID.map { id in groups.contains(where: { $0.id == id }) } == true
        )
        let overlayOpen = showWorldViewer
            || showsExpandedAlanMasa
            || (activeCall != nil && !callMinimized && !isAlanHangout)
        // Safety net: hide chrome only while a real conversation or overlay is on screen.
        return chatPresented || overlayOpen
    }

    func enterConversationChrome(_ id: String) {
        conversationChromeIDs.insert(id)
    }

    func leaveConversationChrome(_ id: String) {
        conversationChromeIDs.remove(id)
    }
    @Published var composerMode: ComposerMode = .keyboard
    @Published var pinEntry = ""
    @Published var lastNudgeAt: [String: Date] = [:]
    @Published var dissolving = false
    @Published var signingOut = false
    @Published var backupPendingRestore: Bool = UserDefaults.standard.bool(forKey: "kode.backup.pendingRestore")
    private var backupDebounceTask: Task<Void, Never>?
    private var activeBackupTask: Task<Bool, Never>?
    private var backupSyncNeedsFollowUp = false
    private var lastBackupUploadAt: Date = .distantPast
    var circleRecoveryNotified = false
    private var backupRestoreCompleted: Bool {
        onboarded && !backupPendingRestore
    }
    private func setBackupPendingRestore(_ pending: Bool) {
        backupPendingRestore = pending
        UserDefaults.standard.set(pending, forKey: "kode.backup.pendingRestore")
    }
    private var backupRev: Int {
        get { UserDefaults.standard.integer(forKey: "kode.backup.rev") }
        set { UserDefaults.standard.set(newValue, forKey: "kode.backup.rev") }
    }
    private var lastBackupDigest: String? {
        get { UserDefaults.standard.string(forKey: "kode.backup.lastDigest") }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue, forKey: "kode.backup.lastDigest")
            } else {
                UserDefaults.standard.removeObject(forKey: "kode.backup.lastDigest")
            }
        }
    }
    @Published var typingContactID: String?
    @Published var typingState: TypingState = .idle
    @Published var threadTyping: [String: [(id: String, name: String)]] = [:]
    @Published var viewingViewOnceID: String?
    @Published var screenCaptured = false
    @Published var playingVoiceID: String?
    @Published var voicePlaybackProgress: Double = 0
    @Published var voicePlaybackPlaying = false
    @Published var voicePlaybackRate: Float = 1
    var telsizDestructTasks: [String: Task<Void, Never>] = [:]
    var telsizPlaybackEndedAt: [String: Date] = [:]
    var telsizReplayAt: [String: Date] = [:]
    @Published var presenceClock = Date()
    @Published var decryptNotice: String?
    @Published var speakingIDs: Set<String> = []
    @Published var pendingInvites: [PendingInvite] = []
    @Published var feedActivity: [FeedActivityItem] = []
    @Published var storyAudience: [String: StoryAudience] = [:]
    var unreadActivityCount: Int { feedActivity.filter { !$0.read && NotificationCopy.belongsInInbox(kind: $0.kind) }.count }

    let identity: IdentityStore
    let vault: SecureVault
    let haptics = HapticsAudio()
    let relay = RelayClient()
    let callsBridge = CallKitBridge.shared
    let callEngine = VoiceCallEngine()
    let callRelay = CallRelay()
    let callCamera = CallCamera()
    let webrtc = WebRTCCallEngine()
    let sfu = SFUCallEngine()
    let nowPlayingManager = NowPlayingManager()
    @Published var incomingCall: CallRecord?
    @Published var callPhase: String = ""
    @Published var sessionInviteCode: String = ""
    @Published var meetExpiresAt: Date?
    private var outbox: [OutboxItem] = []
    private var failedEnvelopeIDs: Set<String> = []
    private var seenSharedCallIDs: Set<String> = []
    private var failedEnvelopeOrder: [String] = []
    var decryptBannerSenders: Set<String> = []
    @Published var friendRepairIDs: Set<String> = []
    @Published var friendRepairVisibleIDs: Set<String> = []
    private var lastFriendIntroAt: [String: Date] = [:]
    private var friendshipKeysUpdatedIDs: Set<String> = []
    private var lastPeerTrafficAt: [String: Date] = [:]
    private var pendingHealBannerSenders: Set<String> = []
    private var unknownInbound: [(mailbox: String, id: String, blob: Data)] = []
    @Published var identityRevealed = false
    var isAuthenticating = false
    var recentlyUnlockedUntil = Date.distantPast
    private var enteredBackground = false

    private var sessions: [String: RatchetState] = [:]
    private var demoPeer: LocalIdentity?
    private var purgeTimer: Timer?
    private var coverTimer: Timer?
    private var screenshotObserver: NSObjectProtocol?
    private var captureObserver: NSObjectProtocol?
    private var backgroundedAt: Date?
    private var lastActivitySent: [String: Date] = [:]
    private var typingExpiry: [String: Date] = [:]
    var callContactID: String?
    var callRoom = ""
    private var callSecret = Data()
    var callKey = Data()
    private var ringTimeout: Task<Void, Never>?
    private var fallbackMachine = CallFallbackMachine()
    private var fallbackTimer: Task<Void, Never>?
    private var signalSeq: UInt32 = 0
    private var callSession = CallSessionMachine()
    private var pendingCallSignalBlobs: [Data] = []
    private var webrtcReady = false
    private var sdpRetransmitTask: Task<Void, Never>?
    private var mailboxSignalRetry: Task<Void, Never>?
    private var webrtcRemoteTrack: RTCVideoTrack?
    private var webrtcLocalTrack: RTCVideoTrack?
    private var relayMediaStarted = false
    private var usingSFU = false
    var usingFrameVoice = false
    var frameVoiceSession = ""
    var frameVoiceRosterTask: Task<Void, Never>?
    var mediaEpoch: UInt32 = 1
    @Published var sfuRoster: SFURosterSnapshot?
    private let cryptoQueue = DispatchQueue(label: "app.kode.crypto", qos: .userInitiated)
    private var cryptoTail: Task<Void, Never>?
    private let persistQueue = DispatchQueue(label: "app.kode.persist", qos: .utility)
    private var persistWork: DispatchWorkItem?
    private var presenceTimer: Timer?
    private var heartbeatTimer: Timer?
    private var lastUserActivity = Date()
    var appIsActive = true

    var palette: KODEPalette { KODEPalette.make(theme: settings.theme, accentHex: settings.accentHex) }
    var kodeID: String { identity.kodeID }
    var language: AppLanguage { AppLanguage(rawValue: settings.language) ?? .system }
    var layoutDirection: LayoutDirection { language.isRTL ? .rightToLeft : .leftToRight }

    func t(_ key: String) -> String {
        L10n.t(key, language: language)
    }

    func setProfilePhoto(_ data: Data) {
        var cleaned = Self.compressProfilePhotoForBackup(MediaSanitizer.stripEXIF(from: data), maxBytes: 240_000)
            ?? MediaSanitizer.stripEXIF(from: data)
        if let old = profile.photoFile { vault.deleteBlob(old) }
        if profile.avatarPreset.isSparkPremium {
            profile.avatarPreset = .classicOne
            profile.avatarSymbol = AvatarPreset.classicOne.symbol
        }
        profile.photoFile = vault.writeBlob(cleaned, name: "avatar.sealed.jpg")
        MemoryZeroize.wipe(&cleaned)
        persist()
        broadcastProfile(force: true)
        toast = "Profil fotoğrafı güncellendi"
    }

    func removeProfilePhoto() {
        if let file = profile.photoFile { vault.deleteBlob(file) }
        profile.photoFile = nil
        persist()
        broadcastProfile(force: true)
        toast = "Profil fotoğrafı silindi"
    }

    func contactImage(_ contact: Contact) -> UIImage? {
        guard !contact.avatarHidden, !SparkStoreCatalog.isSparkPremiumPreset(contact.avatarPreset),
              let file = contact.photoFile, let data = vault.readBlob(file) else { return nil }
        return UIImage(data: data)
    }

    func profileThumbnail() -> Data? {
        guard !profile.avatarPreset.isSparkPremium, let image = profileImage(), let data = image.jpegData(compressionQuality: 0.72) else { return nil }
        return MediaSanitizer.squareThumbnail(from: data, side: 96)
    }

    func profileImage() -> UIImage? {
        guard !profile.avatarPreset.isSparkPremium, let file = profile.photoFile, let data = vault.readBlob(file) else { return nil }
        return UIImage(data: data)
    }

    func avatarImage(personID: String? = nil, name: String = "", callIdentity: String? = nil) -> UIImage? {
        if let callIdentity {
            if callIdentity == localCallIdentity { return profileImage() }
            if let contact = contacts.first(where: { callIdentityHex($0.signingPub) == callIdentity }) {
                return contactImage(contact)
            }
            for group in groups {
                if let member = group.members.first(where: { member in
                    guard let pub = member.signingPub else { return false }
                    return callIdentityHex(pub) == callIdentity
                }) {
                    return avatarImage(personID: member.id, name: member.displayName)
                }
            }
            for alan in alanlar {
                if let member = alan.members.first(where: { member in
                    guard let pub = member.signingPub else { return false }
                    return callIdentityHex(pub) == callIdentity
                }) {
                    return avatarImage(personID: member.id, name: member.displayName)
                }
            }
        }
        if personID == kodeID { return profileImage() }
        if let personID, let contact = contacts.first(where: { $0.id == personID }) {
            return contactImage(contact)
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            if trimmed == profile.displayName || trimmed == ownFeedAuthorName() || trimmed == "Sen" {
                return profileImage()
            }
            if let contact = contacts.first(where: { $0.shownName == trimmed || $0.displayName == trimmed }) {
                return contactImage(contact)
            }
        }
        if let personID, let cached = memberAvatarImage(personID) { return cached }
        return nil
    }

    func avatarPreset(personID: String? = nil, name: String = "", callIdentity: String? = nil) -> String {
        if let resolved = resolvedPersonID(personID: personID, name: name, callIdentity: callIdentity) {
            if resolved == kodeID { return profile.avatarPreset.rawValue }
            if let contact = contacts.first(where: { $0.id == resolved }) { return contact.avatarPreset }
            if let preset = memberAvatarPreset[resolved] { return preset }
        }
        return AvatarPreset.classicOne.rawValue
    }

    func avatarFrame(personID: String? = nil, name: String = "", callIdentity: String? = nil) -> String? {
        if let resolved = resolvedPersonID(personID: personID, name: name, callIdentity: callIdentity) {
            if resolved == kodeID { return profile.effectiveAvatarFrame }
            if let contact = contacts.first(where: { $0.id == resolved }) {
                return contact.avatarFrame ?? AvatarPreset.parse(contact.avatarPreset).frameID
            }
            return memberAvatarFrame[resolved] ?? memberAvatarPreset[resolved].flatMap { AvatarPreset.parse($0).frameID }
        }
        return nil
    }

    /// Global Spark avatar motion. Güç Modu stops every Spark avatar animation in the app.
    var sparkAvatarMotionEnabled: Bool {
        !powerModeEnabled && !settings.reduceMotion && !UIAccessibility.isReduceMotionEnabled
    }

    func avatarAnimated(personID: String? = nil, name: String = "", callIdentity: String? = nil) -> Bool {
        guard sparkAvatarMotionEnabled else { return false }
        if let resolved = resolvedPersonID(personID: personID, name: name, callIdentity: callIdentity) {
            if resolved == kodeID { return true }
            if let contact = contacts.first(where: { $0.id == resolved }) { return contact.avatarAnimated }
        }
        return true
    }

    func togglePowerMode() {
        setPowerModeEnabled(!powerModeEnabled)
    }

    func setPowerModeEnabled(_ enabled: Bool) {
        powerModeEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "kode.powerModeEnabled")
        if !enabled, !profile.avatarAnimated {
            updateProfile { $0.avatarAnimated = true }
        }
        toast = enabled ? "Güç Modu açık · animasyonlar durdu" : "Güç Modu kapalı"
    }

    var ownsSparkleMistik: Bool {
        ownedSparkItems.contains(SparkStoreCatalog.mistikAvatarItemID)
    }

    func ownsSparkCharacter(_ character: SparkCharacterID) -> Bool {
        ownedSparkItems.contains(character.storeItemID)
    }

    var ownsAnySparkCharacter: Bool {
        SparkCharacterID.allCases.contains { ownsSparkCharacter($0) }
    }

    /// The Spark character actively shown on the local user's profile avatar, if owned.
    var activeSparkCharacter: SparkCharacterID? {
        guard profile.photoFile == nil,
              let ch = profile.avatarPreset.sparkCharacter,
              ownsSparkCharacter(ch) else { return nil }
        return ch
    }

    func openKODEWorld(tab: String = "magaza") {
        showSpark = false
        selectedTab = 1
        worldHubRequestedTab = tab
        if tab == "studyo" { worldHubOpenStudio = true }
    }

    func setSparkFrameStyle(_ style: SparkFrameStyle, for character: SparkCharacterID) {
        guard ownsSparkCharacter(character) else {
            toast = "Bu çerçeve \(character.displayName) paketiyle açılır"
            openKODEWorld(tab: "magaza")
            return
        }
        updateProfile {
            switch character {
            case .mistik: $0.mistikFrameStyle = style.rawValue
            case .duman: $0.dumanFrameStyle = style.rawValue
            case .pera: $0.peraFrameStyle = style.rawValue
            case .kaptan: $0.kaptanFrameStyle = style.rawValue
            case .yanki: $0.yankiFrameStyle = style.rawValue
            }
        }
        refreshAdminAlanMistikStyles()
        toast = "Çerçeve: \(style.title)"
    }

    func setSparkInviteCardStyle(_ style: SparkInviteCardStyle, for character: SparkCharacterID) {
        if style.isPremium && !ownsSparkCharacter(character) {
            toast = "Özel davet kartları \(character.displayName) paketiyle açılır"
            openKODEWorld(tab: "magaza")
            return
        }
        updateProfile {
            switch character {
            case .mistik: $0.mistikInviteCardStyle = style.rawValue
            case .duman: $0.dumanInviteCardStyle = style.rawValue
            case .pera: $0.peraInviteCardStyle = style.rawValue
            case .kaptan: $0.kaptanInviteCardStyle = style.rawValue
            case .yanki: $0.yankiInviteCardStyle = style.rawValue
            }
        }
        refreshAdminAlanMistikStyles()
        toast = "Davet kartı: \(style.title)"
    }

    func setAvatarAnimated(_ animated: Bool) {
        updateProfile { $0.avatarAnimated = animated }
        toast = animated ? "Animasyonlu profil avatarı açıldı" : "Hareketsiz profil avatarı seçildi"
    }

    var activeProfileCover: SparkProfileCoverStyle? {
        profile.effectiveProfileCover(ownedItems: ownedSparkItems)
    }

    var ownedProfileCoverStyles: [SparkProfileCoverStyle] {
        SparkProfileCoverStyle.allCases.filter { ownsSparkCharacter($0.character) }
    }

    func setProfileCoverEnabled(_ enabled: Bool) {
        guard activeSparkCharacter != nil else {
            toast = "Profil kapağı yalnızca Spark avatar kullanıcılarında aktiftir"
            return
        }
        updateProfile { $0.profileCoverEnabled = enabled }
        toast = enabled ? "Profil kapağı açıldı" : "Profil kapağı kapatıldı"
    }

    func setProfileCoverStyle(_ style: SparkProfileCoverStyle) {
        guard ownsSparkCharacter(style.character) else {
            toast = "Bu kapak \(style.character.displayName) paketiyle açılır"
            openKODEWorld(tab: "magaza")
            return
        }
        guard activeSparkCharacter != nil else {
            toast = "Profil kapağı için önce bir Spark avatarı seç"
            return
        }
        updateProfile {
            $0.profileCoverStyle = style.rawValue
            $0.profileCoverEnabled = true
        }
        toast = "Profil kapağı: \(style.title)"
    }

    var activeCallWallpaper: SparkCallWallpaperStyle? {
        profile.effectiveCallWallpaper(ownedItems: ownedSparkItems)
    }

    var ownedCallWallpaperStyles: [SparkCallWallpaperStyle] {
        SparkCallWallpaperStyle.allCases.filter { ownsSparkCharacter($0.character) }
    }

    func setCallWallpaperEnabled(_ enabled: Bool) {
        guard ownsAnySparkCharacter else {
            toast = "Özel arama ekranı Spark karakter paketleriyle açılır"
            return
        }
        updateProfile { $0.callWallpaperEnabled = enabled }
        toast = enabled ? "Özel arama ekranı açıldı" : "Özel arama ekranı kapatıldı"
    }

    func setCallWallpaperStyle(_ style: SparkCallWallpaperStyle) {
        guard ownsSparkCharacter(style.character) else {
            toast = "Bu arama ekranı \(style.character.displayName) paketiyle açılır"
            openKODEWorld(tab: "magaza")
            return
        }
        updateProfile {
            $0.callWallpaperStyle = style.rawValue
            $0.callWallpaperEnabled = true
        }
        toast = "Arama ekranı: \(style.title)"
    }

    func setMistikFrameStyle(_ style: MistikFrameStyle) {
        guard ownsSparkleMistik else {
            toast = "Bu çerçeve Sparkle Mıstık paketiyle açılır"
            openKODEWorld(tab: "magaza")
            return
        }
        updateProfile { $0.mistikFrameStyle = style.rawValue }
        refreshAdminAlanMistikStyles()
        toast = "Çerçeve: \(style.title)"
    }

    func setMistikInviteCardStyle(_ style: MistikInviteCardStyle) {
        if style.isPremium && !ownsSparkleMistik {
            toast = "Özel davet kartları Sparkle Mıstık paketiyle açılır"
            openKODEWorld(tab: "magaza")
            return
        }
        updateProfile { $0.mistikInviteCardStyle = style.rawValue }
        refreshAdminAlanMistikStyles()
        toast = "Davet kartı: \(style.title)"
    }

    private func resolvedPersonID(personID: String?, name: String, callIdentity: String?) -> String? {
        if let personID, !personID.isEmpty {
            if personID == kodeID { return personID }
            if contacts.contains(where: { $0.id == personID }) { return personID }
            if memberAvatarPreset[personID] != nil || memberAvatarFiles[personID] != nil { return personID }
        }
        if let callIdentity {
            if callIdentity == localCallIdentity { return kodeID }
            if let contact = contacts.first(where: { callIdentityHex($0.signingPub) == callIdentity }) { return contact.id }
            for group in groups {
                if let member = group.members.first(where: { member in
                    guard let pub = member.signingPub else { return false }
                    return callIdentityHex(pub) == callIdentity
                }) { return member.id }
            }
            for alan in alanlar {
                if let member = alan.members.first(where: { member in
                    guard let pub = member.signingPub else { return false }
                    return callIdentityHex(pub) == callIdentity
                }) { return member.id }
            }
        }
        if name == profile.displayName || name == ownFeedAuthorName() || name == "Sen" { return kodeID }
        if let contact = contacts.first(where: { $0.shownName == name || $0.displayName == name }) { return contact.id }
        return nil
    }

    private func memberAvatarImage(_ personID: String) -> UIImage? {
        guard !SparkStoreCatalog.isSparkPremiumPreset(memberAvatarPreset[personID] ?? ""),
              let file = memberAvatarFiles[personID], let data = vault.readBlob(file) else { return nil }
        return UIImage(data: data)
    }

    private func callIdentityHex(_ pub: Data) -> String {
        SHA256.hash(data: pub).map { String(format: "%02x", $0) }.joined()
    }

    init() {
        Hardening.applyProcessWide()
        InstallBootstrap.run()
        IdentitySchemaMigration.run()
        identity = IdentityStore()
        RelayAuth.configure(privateKey: identity.identity.signingPrivate)
        vault = SecureVault()
        nowPlayingManager.model = self
        relay.delegate = self
        callsBridge.onAudioActivate = { session in
            Task { @MainActor in CallAudioController.shared.callKitDidActivate(session) }
        }
        callsBridge.onAudioDeactivate = { session in
            Task { @MainActor in CallAudioController.shared.callKitDidDeactivate(session) }
        }
        callsBridge.onAnswer = { [weak self] _ in
            Task { @MainActor in self?.answerIncomingCall() }
        }
        callsBridge.onEnd = { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.applyingCallKitEnd = true
                if self.incomingCall != nil {
                    self.declineIncomingCall()
                } else if self.activeCall != nil {
                    self.endCall()
                }
                self.applyingCallKitEnd = false
            }
        }
        VoIPPushRegistry.shared.onToken = { [weak self] token in
            Task { @MainActor in
                self?.voipToken = token
                self?.registerVoIPTokenIfNeeded()
            }
        }
        VoIPPushRegistry.shared.onIncoming = { [weak self] _, callID in
            Task { @MainActor in
                self?.pendingVoIPCallID = callID
                self?.relay.ensureConnected()
            }
        }
        VoIPPushRegistry.shared.start()
        PushNotificationBridge.shared.onToken = { [weak self] token in
            Task { @MainActor in
                self?.apnsToken = token
                self?.registerAPNsTokenIfNeeded()
            }
        }
        PushNotificationBridge.shared.onTap = { [weak self] kind in
            Task { @MainActor in
                self?.handlePushNotificationTap(kind: kind)
            }
        }
        wireRichNotificationCallbacks()
        if !PushNotificationBridge.shared.latestToken.isEmpty {
            apnsToken = PushNotificationBridge.shared.latestToken
            registerAPNsTokenIfNeeded()
        }
        CallAudioController.shared.onRouteChange = { [weak self] output, headset in
            Task { @MainActor in
                self?.callSpeaker = output == .speaker
                self?.callBluetooth = headset
                self?.callHeadsetAvailable = headset
                self?.callAudioOutput = output
            }
        }
        CallAudioController.shared.onAudioRestored = { [weak self] in
            Task { @MainActor in
                self?.restoreCallAudio()
            }
        }
        haptics.onPlaybackProgress = { [weak self] current, duration, playing in
            Task { @MainActor in
                guard let self else { return }
                self.voicePlaybackProgress = duration > 0 ? current / duration : 0
                self.voicePlaybackPlaying = playing
            }
        }
        haptics.onPlaybackFinished = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let finished = self.playingVoiceID
                self.playingVoiceID = nil
                self.voicePlaybackPlaying = false
                self.voicePlaybackProgress = 0
                if self.activeCall != nil {
                    self.restoreCallAudio()
                } else if let finished {
                    self.noteTelsizPlaybackEnded(finished)
                    self.playNextUnplayedVoice(after: finished)
                }
            }
        }
        restore()
        KODEHaptics.enabled = settings.hapticPattern
        IdentitySchemaMigration.applyPreservedAppearance(to: &settings)
        composerMode = settings.defaultComposer
        if settings.pinLock || settings.biometricLock { locked = true }
        startPurgeLoop()
        observeLifecycle()
        settings.relayURL = Self.liveRelayURL
        settings.demoMode = false
        #if DEBUG
        KODEDebug.deliveryTiming = true
        #endif
        relay.onPollCycle = { [weak self] in
            Task { @MainActor in
                self?.flushOutbox()
            }
        }
        relay.connect(urlString: Self.liveRelayURL)
        watchOwnInbox()
        if onboarded { watchOwnInbox() }
        refreshCoverTraffic()
        resetLegacyAlternateIconIfNeeded()
        applyInterfaceStyle()
        if onboarded && !profile.setupComplete && !profile.displayName.isEmpty {
            profile.setupComplete = true
        }
        if vault.storeUnreadable {
            toast = "Yerel kayıt açılamadı. Sohbetler silinmedi."
        } else {
            persist()
        }
        nowPlayingManager.start()
        startPresenceLifecycle()
        loadChatPrefs()
        loadFailedEnvelopeIDs()
        if onboarded { noteUserActivity() }
        ensureProfileIdentity()
        if onboarded && !vault.storeUnreadable {
            if backupPendingRestore {
                Task { @MainActor [weak self] in
                    _ = await self?.retryPendingBackupRestore()
                }
            } else {
                scheduleBackupSync(immediate: false)
            }
        }
    }

    var ownUsername: String {
        UserDefaults.standard.string(forKey: "kode.username") ?? ""
    }

    var ownNickname: String {
        ProfileNickname.shown(profile.displayName, username: ownUsername)
    }

    var ownNote: String {
        ProfileNotes.shown(notes: profile.notes, selected: profile.selectedNoteIndex, bio: profile.bio)
    }

    func ensureProfileIdentity() {
        var changed = false
        if ProfileNickname.needsFill(profile.displayName) {
            let salt = Int.random(in: 0...2)
            profile.displayName = ProfileNickname.generated(username: ownUsername, salt: salt)
            changed = true
        }
        let notes = ProfileNotes.sanitized(profile.notes, bio: profile.bio)
        if notes != profile.notes {
            profile.notes = notes
            changed = true
        }
        let shown = ProfileNotes.shown(notes: profile.notes, selected: profile.selectedNoteIndex, bio: profile.bio)
        if profile.bio != shown {
            profile.bio = shown
            changed = true
        }
        if changed {
            persist()
            if onboarded { broadcastProfile() }
        }
    }

    func saveOwnNickname(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.displayName = ProfileNickname.needsFill(trimmed)
            ? ProfileNickname.generated(username: ownUsername, salt: Int.random(in: 0...2))
            : trimmed
        persist()
        broadcastProfile()
    }

    func saveOwnNotes(_ notes: [String], selected: Int) {
        profile.notes = ProfileNotes.sanitized(notes, bio: profile.bio)
        profile.selectedNoteIndex = min(max(selected, 0), ProfileNotes.limit - 1)
        profile.bio = ProfileNotes.shown(notes: profile.notes, selected: profile.selectedNoteIndex, bio: profile.bio)
        persist()
        broadcastProfile()
    }

    static let liveRelayURL = RelayConfig.baseURL

    var ownInbox: String {
        BlindMailbox.inboxTokenHex(agreementPublic: identity.publicIdentity.agreement)
    }

    var sessionInvitePayload: String {
        MeetCode.qrPayload(for: sessionInviteCode)
    }

    func watchOwnInbox() {
        relay.watchInbox(ownInbox)
        watchSocialMailboxes()
    }

    func handshakeCard() -> HandshakeCard {
        let shared = profile.sharedProfile(
            photoJPEG: profileThumbnail(),
            shareAvatar: settings.shareAvatar,
            shareAbout: settings.shareAbout,
            hideNowPlaying: settings.hideNowPlaying,
            hideLastSeen: settings.hideLastSeen,
            ownedSparkItems: ownedSparkItems
        )
        return HandshakeCard(
            kodeID: kodeID,
            displayName: ownNickname,
            avatarStyle: shared.avatarStyle ?? "anonim",
            agreementPub: identity.publicIdentity.agreement,
            signingPub: identity.publicIdentity.signing,
            inboxToken: ownInbox,
            bio: shared.bio,
            presence: shared.presence,
            photoJPEG: shared.photoJPEG,
            avatarHidden: shared.avatarHidden,
            aboutHidden: shared.aboutHidden
        )
    }

    func startMeetCode() {
        sessionInviteCode = MeetCode.generate()
        meetExpiresAt = Date().addingTimeInterval(MeetCode.ttl)
        guard let blob = try? handshakeCard().sealedBlob() else {
            toast = "Davet kartı hazırlanamadı"
            return
        }
        relay.createHandshake(slot: MeetCode.slotToken(for: sessionInviteCode), card: blob) { [weak self] ok in
            if ok {
                self?.pollMeetClaim()
            } else {
                self?.toast = "Buluşma kodu yayınlanamadı"
            }
        }
    }

    var profileShareLink: String {
        let user = UserDefaults.standard.string(forKey: "kode.username") ?? ""
        let base = KodeLinkConfig.KODE_LINK_BASE.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !user.isEmpty, !settings.hideUsername {
            return KodeLink.profileURL(username: user)
        }
        return base
    }

    var meetShareLink: String {
        profileShareLink
    }

    private func pollMeetClaim() {
        guard Date() < (meetExpiresAt ?? .distantPast), !sessionInviteCode.isEmpty else { return }
        let slot = MeetCode.slotToken(for: sessionInviteCode)
        relay.pollHandshake(slot: slot) { [weak self] blob in
            guard let self else { return }
            if let blob, let card = try? HandshakeCard.open(blob: blob) {
                self.saveHandshakeContact(card)
                self.sessionInviteCode = ""
                self.toast = "Kişi eklendi"
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                self.pollMeetClaim()
            }
        }
    }

    var maskedKodeID: String {
        identityRevealed ? kodeID : "••••-••••"
    }

    func restore() {
        guard let snap = vault.load() else { return }
        contacts = snap.contacts
        let savedNames = UserDefaults.standard.dictionary(forKey: "kode.contactUsernames") as? [String: String] ?? [:]
        let hiddenNames = Set(UserDefaults.standard.stringArray(forKey: "kode.hiddenUsernames") ?? [])
        for idx in contacts.indices {
            contacts[idx].username = savedNames[contacts[idx].id] ?? contacts[idx].username
            contacts[idx].hideUsername = hiddenNames.contains(contacts[idx].id)
        }
        messages = snap.messages.map { message in
            var copy = message
            copy.expiresAt = MessageExpiry.clamped(
                createdAt: message.createdAt,
                expiresAt: message.expiresAt,
                sharedThread: ConversationRetentionPolicy.isSharedThread(message.contactID)
            )
            return hydrateMediaMessage(copy)
        }
        calls = snap.calls
        profile = snap.profile
        if UserDefaults.standard.object(forKey: "kode.powerModeEnabled") == nil, profile.avatarAnimated == false {
            powerModeEnabled = true
            UserDefaults.standard.set(true, forKey: "kode.powerModeEnabled")
        }
        settings = snap.settings
        settings.relayURL = Self.liveRelayURL
        settings.demoMode = false
        sessions = snap.sessions
        outbox = snap.outbox
        onboarded = snap.onboarded
        refreshWelcomeSparkReward()
        restoreSocial(snap)
        if onboarded && !profile.setupComplete && profile.displayName.isEmpty == false {
            profile.setupComplete = true
        }
        ensureProfileIdentity()
    }

    func saveHandshakeContact(_ card: HandshakeCard) {
        let initiator = PairwiseRole.isInitiator(localID: kodeID, remoteID: card.kodeID)
        if let idx = contacts.firstIndex(where: { $0.id == card.kodeID }) {
            if contacts[idx].agreementPub != card.agreementPub || contacts[idx].signingPub != card.signingPub {
                contacts[idx].verified = false
                contacts[idx].keyChanged = true
                noteIdentityKeyChange(contacts[idx])
            }
            contacts[idx].displayName = card.displayName
            contacts[idx].agreementPub = card.agreementPub
            contacts[idx].signingPub = card.signingPub
            contacts[idx].avatarPreset = card.avatarStyle
            contacts[idx].inboxToken = card.inboxToken
            contacts[idx].isInitiator = initiator
            applySharedProfile(card.sharedProfile, at: idx)
        } else {
            var contact = Contact(
                id: card.kodeID,
                displayName: card.displayName,
                statusText: "",
                agreementPub: card.agreementPub,
                signingPub: card.signingPub,
                verified: false,
                blockedUnknown: false,
                isDemo: false,
                avatarPreset: card.avatarStyle,
                isInitiator: initiator,
                inboxToken: card.inboxToken
            )
            applySharedProfile(card.sharedProfile, to: &contact)
            contact.friendship = "pendingOut"
            contact.chatHidden = true
            contacts.append(contact)
            _ = session(for: contact, initiator: initiator)
        }
        persist()
    }

    func persist() {
        guard !vault.storeUnreadable else { return }
        let snapshot = SecureVault.Snapshot(
            contacts: contacts,
            messages: messages,
            calls: calls,
            profile: profile,
            settings: settings,
            sessions: sessions,
            onboarded: onboarded,
            groups: groups,
            alanlar: alanlar,
            feedItems: feedItems,
            feedKeys: feedKeys,
            outbox: outbox,
            pendingInvites: pendingInvites,
            feedActivity: feedActivity,
            pinnedMessageIDs: pinnedMessageIDs,
            threadPolls: threadPolls,
            closeFriendIDs: Array(closeFriendIDs),
            feedItemKeys: feedItemKeys
        )
        persistWork?.cancel()
        let names = Dictionary(uniqueKeysWithValues: contacts.map { ($0.id, $0.username) })
        let hidden = contacts.filter(\.hideUsername).map(\.id)
        let work = DispatchWorkItem { [vault] in
            vault.save(snapshot)
            UserDefaults.standard.set(names, forKey: "kode.contactUsernames")
            UserDefaults.standard.set(hidden, forKey: "kode.hiddenUsernames")
        }
        persistWork = work
        persistQueue.asyncAfter(deadline: .now() + 0.28, execute: work)
        if onboarded && backupRestoreCompleted {
            scheduleBackupSync(immediate: false)
        }
    }

    func flushPersist() {
        persistWork?.cancel()
        persistWork = nil
        guard !vault.storeUnreadable else { return }
        let snapshot = SecureVault.Snapshot(
            contacts: contacts,
            messages: messages,
            calls: calls,
            profile: profile,
            settings: settings,
            sessions: sessions,
            onboarded: onboarded,
            groups: groups,
            alanlar: alanlar,
            feedItems: feedItems,
            feedKeys: feedKeys,
            outbox: outbox,
            pendingInvites: pendingInvites,
            feedActivity: feedActivity
        )
        persistQueue.sync { vault.save(snapshot) }
    }

    func registerAccount(username: String, password: String, displayName: String, invitedBy: String? = nil) async -> Bool {
        guard let normalized = AccountUsername.normalize(username) else {
            toast = "KODE ADI 3–20 karakter olmalı; yalnızca a–z, 0–9, _ ve ."
            return false
        }
        guard password.count >= 8, password.contains(where: \.isLetter), password.contains(where: \.isNumber) else {
            toast = "Parola en az 8 karakter, bir harf ve bir rakam içermeli"
            return false
        }
        do {
            let keys = try AccountCrypto.derive(password: password, username: normalized)
            let backupKey = try AccountCrypto.deriveBackupKey(password: password, username: normalized)
            let blob = try AccountCrypto.sealIdentity(
                agreementPrivate: identity.identity.agreementPrivate.rawRepresentation,
                signingPrivate: identity.identity.signingPrivate.rawRepresentation,
                wrapKey: keys.wrapKey
            )
            let identityHex = SHA256.hash(data: identity.publicIdentity.signing).map { String(format: "%02x", $0) }.joined()
            let ok = await AccountClient.register(
                username: normalized,
                authKey: keys.authKey,
                blob: blob,
                identity: identityHex,
                agreementPub: identity.publicIdentity.agreement,
                signingPub: identity.publicIdentity.signing,
                displayName: displayName,
                inbox: ownInbox,
                invitedBy: invitedBy
            )
            guard ok else {
                toast = Self.accountError(AccountClient.lastError, fallback: "Hesap oluşturulamadı. Bağlantıyı kontrol edin.")
                return false
            }
            KeychainStore.set(backupKey, account: "account.backup.key")
            UserDefaults.standard.set(normalized, forKey: "kode.username")
            backupRev = 0
            lastBackupDigest = nil
            setBackupPendingRestore(false)
            profile.displayName = ProfileNickname.needsFill(displayName)
                ? ProfileNickname.generated(username: normalized, salt: Int.random(in: 0...2))
                : displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            completeOnboarding()
            scheduleBackupSync(immediate: true)
            return true
        } catch {
            toast = "Hesap oluşturulamadı"
            return false
        }
    }

    static func accountError(_ code: String?, fallback: String) -> String {
        switch code {
        case "username_taken": return "Bu KODE ADI alınmış"
        case "bad_account", "bad_username": return "KODE ADI geçersiz"
        case "unauthorized", "bad_auth", "not_found": return "KODE ADI veya parola hatalı"
        case "network": return "Bağlantı kurulamadı. Ağı kontrol edin."
        case "rate_limited": return "Çok fazla deneme. Biraz bekleyin."
        case "account_unavailable": return "Bu hesap kullanılamıyor"
        default: return fallback
        }
    }

    func loginAccount(username: String, password: String) async -> Bool {
        guard let normalized = AccountUsername.normalize(username) else {
            toast = "KODE ADI 3–20 karakter olmalı; yalnızca a–z, 0–9, _ ve ."
            return false
        }
        do {
            let keys = try AccountCrypto.derive(password: password, username: normalized)
            let backupPasswordKey = try AccountCrypto.deriveBackupKey(password: password, username: normalized)
            guard let json = await AccountClient.login(username: normalized, authKey: keys.authKey),
                  let blobB64 = json["blob"] as? String,
                  let blob = Data(base64Encoded: blobB64) else {
                toast = Self.accountError(AccountClient.lastError, fallback: "KODE ADI veya parola hatalı")
                return false
            }
            let opened = try AccountCrypto.openIdentity(blob: blob, wrapKey: keys.wrapKey)
            guard let agreement = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: opened.agreement),
                  let signing = try? Curve25519.Signing.PrivateKey(rawRepresentation: opened.signing) else {
                toast = "Giriş yapılamadı"
                return false
            }
            setBackupPendingRestore(true)
            lastBackupDigest = nil
            circleRecoveryNotified = false
            identity.replace(LocalIdentity(agreementPrivate: agreement, signingPrivate: signing))
            RelayAuth.configure(privateKey: signing)
            KeychainStore.set(backupPasswordKey, account: "account.backup.key")
            UserDefaults.standard.set(normalized, forKey: "kode.username")
            if let name = json["displayName"] as? String, !name.isEmpty {
                profile.displayName = name
            }

            var upgradeToPasswordMode = false
            if let fetched = await AccountClient.getBackup() {
                if fetched.exists, let sealed = fetched.blob {
                    let identityBackupKey = try? AccountCrypto.deriveIdentityBackupKey(
                        agreementPrivate: opened.agreement,
                        signingPrivate: opened.signing,
                        username: normalized
                    )
                    if let decrypted = try? VaultBackupCrypto.openAuto(
                        blob: sealed,
                        username: normalized,
                        identityHex: ownRelayIdentity,
                        passwordKey: backupPasswordKey,
                        identityKey: identityBackupKey
                    ),
                       let payload = try? JSONDecoder().decode(SecureVault.CloudBackupPayload.self, from: decrypted.plaintext) {
                        applyCloudBackup(payload, serverRev: fetched.rev)
                        setBackupPendingRestore(false)
                        upgradeToPasswordMode = (decrypted.mode == .identity)
                        lastBackupDigest = upgradeToPasswordMode ? nil : payload.contentDigest()
                    } else {
                        restore()
                        backupRev = fetched.rev
                        setBackupPendingRestore(true)
                        toast = "Şifreli yedek açılamadı. Mevcut yedek korunuyor."
                    }
                } else {
                    restore()
                    backupRev = 0
                    lastBackupDigest = nil
                    setBackupPendingRestore(false)
                }
            } else {
                restore()
                setBackupPendingRestore(true)
                toast = "Yedek indirilemedi. Bağlantı düzelince otomatik denenecek veya Ayarlar'dan tekrar deneyebilirsin."
            }

            onboarded = true
            profile.setupComplete = true
            ensureProfileIdentity()
            watchOwnInbox()
            watchSocialMailboxes()
            persist()
            syncCirclesFromServer()
            Task { await self.refreshSparkStore() }
            if upgradeToPasswordMode {
                scheduleBackupSync(immediate: true)
            }
            return true
        } catch {
            toast = "Giriş yapılamadı"
            return false
        }
    }

    func changeAccountPassword(current: String, next: String) async -> Bool {
        guard let username = UserDefaults.standard.string(forKey: "kode.username") else {
            toast = "KODE ADI bulunamadı"
            return false
        }
        guard next.count >= 8, next.contains(where: \.isLetter), next.contains(where: \.isNumber) else {
            toast = "Parola en az 8 karakter, bir harf ve bir rakam içermeli"
            return false
        }
        do {
            let oldKeys = try AccountCrypto.derive(password: current, username: username)
            guard await AccountClient.login(username: username, authKey: oldKeys.authKey) != nil else {
                toast = "Mevcut parola hatalı"
                return false
            }
            if backupPendingRestore {
                _ = await retryPendingBackupRestore()
            }
            guard VaultBackupGuard.canChangePassword(summary: currentBackupStateSummary()) else {
                toast = "Parola değiştirilmeden önce şifreli yedeğin indirilmesi gerekiyor. Bağlantını kontrol edip tekrar dene."
                return false
            }
            let keys = try AccountCrypto.derive(password: next, username: username)
            let newBackupKey = try AccountCrypto.deriveBackupKey(password: next, username: username)
            let blob = try AccountCrypto.sealIdentity(
                agreementPrivate: identity.identity.agreementPrivate.rawRepresentation,
                signingPrivate: identity.identity.signingPrivate.rawRepresentation,
                wrapKey: keys.wrapKey
            )
            let payload = buildCloudBackupPayload(username: username)
            let payloadDigest = payload.contentDigest()
            let sealedBackup = try? sealBackupPayload(payload, username: username, mode: .password, rootKey: newBackupKey)
            let result = await AccountClient.changePassword(
                authKey: keys.authKey,
                blob: blob,
                backupBlob: sealedBackup,
                backupMode: .password
            )
            if result.ok {
                KeychainStore.set(newBackupKey, account: "account.backup.key")
                if let rev = result.backupRev {
                    backupRev = rev
                    lastBackupDigest = payloadDigest
                    lastBackupUploadAt = Date()
                } else {
                    lastBackupDigest = nil
                    scheduleBackupSync(immediate: true)
                }
            }
            toast = result.ok ? "Parola güncellendi" : Self.accountError(AccountClient.lastError, fallback: "Parola değiştirilemedi")
            return result.ok
        } catch {
            toast = "Parola değiştirilemedi"
            return false
        }
    }

    // MARK: - Encrypted Cloud Vault Backup

    private func currentBackupStateSummary() -> VaultBackupGuard.StateSummary {
        VaultBackupGuard.StateSummary(
            contacts: contacts.count,
            groups: groups.count,
            alanlar: alanlar.count,
            messages: messages.count,
            feedKeys: feedKeys.count,
            onboarded: onboarded,
            storeUnreadable: vault.storeUnreadable,
            restoreCompleted: backupRestoreCompleted
        )
    }

    private func resolveBackupKey(username: String) -> (mode: VaultBackupMode, key: Data)? {
        if let stored = KeychainStore.get("account.backup.key"), stored.count == 32 {
            return (.password, stored)
        }
        if let idKey = try? AccountCrypto.deriveIdentityBackupKey(
            agreementPrivate: identity.identity.agreementPrivate.rawRepresentation,
            signingPrivate: identity.identity.signingPrivate.rawRepresentation,
            username: username
        ) {
            return (.identity, idKey)
        }
        return nil
    }

    private func buildCloudBackupPayload(username: String) -> SecureVault.CloudBackupPayload {
        let now = Date()
        let preservedMessages = messages.filter { msg in
            VaultBackupGuard.shouldPreserveMessage(
                isExpired: msg.isExpired(now: now),
                isKept: keptMessageIDs.contains(msg.id),
                kindRaw: msg.kind.rawValue,
                listened: msg.listened,
                playbackEnded: telsizPlaybackEndedAt[msg.id] != nil,
                viewOnceOpened: msg.viewOnceOpened,
                hasLocalAudioFile: msg.audioFile != nil
            )
        }
        let preservedIDs = Set(preservedMessages.map(\.id))
        let keptIDs = Array(keptMessageIDs.intersection(preservedIDs))
        let validFeed = feedItems.filter { !$0.isExpired }
        let validInvites = pendingInvites.filter { !$0.isExpired }
        let validCalls = settings.callLogRule == .twentyFourHours
            ? calls.filter { now < $0.expiresAt }
            : calls
        let activeMutes = Dictionary(uniqueKeysWithValues: mutedUntil.compactMap { id, until -> (String, Double)? in
            until > now ? (id, until.timeIntervalSince1970) : nil
        })
        let reads = Dictionary(uniqueKeysWithValues: chatLastRead.map { ($0.key, $0.value.timeIntervalSince1970) })

        var cleanProfile = profile
        var photoData: Data? = nil
        if let photoFile = profile.photoFile,
           let raw = vault.readBlob(photoFile) {
            if let fit = Self.compressProfilePhotoForBackup(raw, maxBytes: 240_000) {
                photoData = fit
            } else {
                cleanProfile.photoFile = nil
            }
        } else {
            cleanProfile.photoFile = nil
        }

        let ownFeed = KeychainStore.get("feed.key") ?? feedKeys[kodeID]
        var allFeedKeys = feedKeys
        if let ownFeed, ownFeed.count == 32 {
            allFeedKeys[kodeID] = ownFeed
        }

        return SecureVault.CloudBackupPayload(
            schemaVersion: 1,
            createdAt: now,
            username: username,
            contacts: contacts,
            messages: preservedMessages,
            calls: validCalls,
            profile: cleanProfile,
            profilePhotoData: photoData,
            settings: settings,
            sessions: sessions,
            groups: groups,
            alanlar: alanlar,
            feedItems: validFeed,
            feedKeys: allFeedKeys,
            ownFeedKey: ownFeed,
            pendingInvites: validInvites,
            feedActivity: feedActivity.filter { NotificationCopy.belongsInInbox(kind: $0.kind) },
            keptMessageIDs: keptIDs,
            seenStoryIDs: Array(seenStoryIDs.prefix(200)),
            pinnedChatIDs: pinnedChatIDs,
            nudgeMutedChatIDs: Array(nudgeMutedChatIDs),
            mutedChats: activeMutes,
            chatLastRead: reads,
            worldRulesAccepted: worldRulesAccepted,
            ownedSparkItems: Array(ownedSparkItems)
        )
    }

    private static func compressProfilePhotoForBackup(_ raw: Data, maxBytes: Int = 240_000) -> Data? {
        if raw.count <= maxBytes { return raw }
        guard let image = UIImage(data: raw) else { return nil }
        let maxSides: [CGFloat] = [512, 384, 256, 192]
        let qualities: [CGFloat] = [0.80, 0.65, 0.50, 0.35]
        for maxSide in maxSides {
            let scale = min(1.0, maxSide / max(image.size.width, image.size.height, 1))
            let target = CGSize(
                width: max(1, (image.size.width * scale).rounded()),
                height: max(1, (image.size.height * scale).rounded())
            )
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let rendered = UIGraphicsImageRenderer(size: target, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: target))
            }
            for quality in qualities {
                if let jpeg = rendered.jpegData(compressionQuality: quality), jpeg.count <= maxBytes {
                    return jpeg
                }
            }
        }
        return nil
    }

    private func sealBackupPayload(_ payload: SecureVault.CloudBackupPayload, username: String, mode: VaultBackupMode, rootKey: Data) throws -> Data {
        let plain = try JSONEncoder().encode(payload)
        return try VaultBackupCrypto.seal(
            plaintext: plain,
            mode: mode,
            rootKey: rootKey,
            username: username,
            identityHex: ownRelayIdentity
        )
    }

    private func openCloudBackupBlob(_ blob: Data, username: String) -> (payload: SecureVault.CloudBackupPayload, mode: VaultBackupMode)? {
        let passwordKey = KeychainStore.get("account.backup.key")
        let identityKey = try? AccountCrypto.deriveIdentityBackupKey(
            agreementPrivate: identity.identity.agreementPrivate.rawRepresentation,
            signingPrivate: identity.identity.signingPrivate.rawRepresentation,
            username: username
        )
        guard let decrypted = try? VaultBackupCrypto.openAuto(
            blob: blob,
            username: username,
            identityHex: ownRelayIdentity,
            passwordKey: passwordKey,
            identityKey: identityKey
        ),
              let payload = try? JSONDecoder().decode(SecureVault.CloudBackupPayload.self, from: decrypted.plaintext) else {
            return nil
        }
        return (payload, decrypted.mode)
    }

    @discardableResult
    func retryPendingBackupRestore(showToast: Bool = false) async -> Bool {
        guard onboarded, !vault.storeUnreadable, backupPendingRestore else { return !backupPendingRestore }
        guard let username = UserDefaults.standard.string(forKey: "kode.username"),
              let normalized = AccountUsername.normalize(username) else {
            return false
        }
        guard let fetched = await AccountClient.getBackup() else {
            if showToast {
                toast = "Yedek indirilemedi. Bağlantını kontrol edip tekrar dene."
            }
            return false
        }
        if !fetched.exists {
            backupRev = 0
            lastBackupDigest = nil
            setBackupPendingRestore(false)
            scheduleBackupSync(immediate: false)
            if showToast { toast = "Sunucuda eski yedek yok; mevcut verilerin yedeklenecek." }
            return true
        }
        guard let sealed = fetched.blob,
              let opened = openCloudBackupBlob(sealed, username: normalized) else {
            backupRev = max(backupRev, fetched.rev)
            setBackupPendingRestore(true)
            if showToast { toast = "Şifreli yedek açılamadı. Mevcut yedek korunuyor." }
            return false
        }

        let localPayload = buildCloudBackupPayload(username: normalized)
        let merged = SecureVault.CloudBackupPayload.merged(local: localPayload, server: opened.payload)
        applyCloudBackup(merged, serverRev: fetched.rev)
        setBackupPendingRestore(false)
        persist()
        watchSocialMailboxes()
        syncCirclesFromServer()

        let serverDigest = opened.payload.contentDigest()
        let mergedDigest = merged.contentDigest()
        if opened.mode == .identity || mergedDigest != serverDigest {
            lastBackupDigest = nil
            scheduleBackupSync(immediate: true)
        } else {
            lastBackupDigest = serverDigest
        }
        if showToast { toast = "Şifreli yedek geri yüklendi." }
        return true
    }

    private func applyCloudBackup(_ payload: SecureVault.CloudBackupPayload, serverRev: Int) {
        let now = Date()
        contacts = payload.contacts
        groups = payload.groups
        alanlar = payload.alanlar
        sessions = payload.sessions
        keptMessageIDs = Set(payload.keptMessageIDs)
        messages = payload.messages.compactMap { message -> ChatMessage? in
            var copy = message
            copy.expiresAt = MessageExpiry.clamped(
                createdAt: message.createdAt,
                expiresAt: message.expiresAt,
                sharedThread: ConversationRetentionPolicy.isSharedThread(message.contactID)
            )
            guard VaultBackupGuard.shouldPreserveMessage(
                isExpired: copy.isExpired(now: now),
                isKept: keptMessageIDs.contains(copy.id),
                kindRaw: copy.kind.rawValue,
                listened: copy.listened,
                playbackEnded: false,
                viewOnceOpened: copy.viewOnceOpened,
                hasLocalAudioFile: copy.audioFile != nil
            ) else { return nil }
            return hydrateMediaMessage(copy)
        }
        let validMsgIDs = Set(messages.map(\.id))
        keptMessageIDs = keptMessageIDs.intersection(validMsgIDs)

        let filteredCalls = payload.calls.filter { Self.shouldRecordInCallHistory(contactID: $0.contactID) }
        calls = payload.settings.callLogRule == .twentyFourHours
            ? filteredCalls.filter { now < $0.expiresAt }
            : filteredCalls
        feedItems = payload.feedItems.filter { !$0.isExpired }
        feedKeys = payload.feedKeys
        if let ownKey = payload.ownFeedKey ?? payload.feedKeys[kodeID], ownKey.count == 32 {
            KeychainStore.set(ownKey, account: "feed.key")
            feedKeys[kodeID] = ownKey
        } else {
            ensureFeedKey()
        }
        pendingInvites = payload.pendingInvites.filter { !$0.isExpired }
        _ = normalizeStoredAlanIcons()
        feedActivity = payload.feedActivity.filter { NotificationCopy.belongsInInbox(kind: $0.kind) }

        profile = payload.profile
        if let photoData = payload.profilePhotoData, !photoData.isEmpty {
            let name = profile.photoFile ?? "profile-avatar.jpg"
            profile.photoFile = vault.writeBlob(photoData, name: name)
        } else {
            profile.photoFile = nil
        }

        settings = payload.settings
        settings.relayURL = Self.liveRelayURL
        settings.demoMode = false
        if KeychainStore.get("pin.unlock.hash") == nil {
            settings.pinLock = false
        }
        KODEHaptics.enabled = settings.hapticPattern
        applyInterfaceStyle()

        seenStoryIDs = Set(payload.seenStoryIDs)
        pinnedChatIDs = payload.pinnedChatIDs
        nudgeMutedChatIDs = Set(payload.nudgeMutedChatIDs)
        mutedUntil = Dictionary(uniqueKeysWithValues: payload.mutedChats.compactMap { id, ts -> (String, Date)? in
            let date = Date(timeIntervalSince1970: ts)
            return date > now ? (id, date) : nil
        })
        chatLastRead = Dictionary(uniqueKeysWithValues: payload.chatLastRead.map { ($0.key, Date(timeIntervalSince1970: $0.value)) })
        worldRulesAccepted = payload.worldRulesAccepted
        ownedSparkItems = Set(payload.ownedSparkItems)

        UserDefaults.standard.set(Array(keptMessageIDs), forKey: "kode.keptMessages")
        UserDefaults.standard.set(Array(seenStoryIDs), forKey: "kode.seenStories")
        UserDefaults.standard.set(pinnedChatIDs, forKey: "kode.pins")
        UserDefaults.standard.set(Array(nudgeMutedChatIDs), forKey: "kode.nudgeMutes")
        UserDefaults.standard.set(payload.mutedChats, forKey: "kode.mutes")
        UserDefaults.standard.set(payload.chatLastRead, forKey: "kode.chatLastRead")
        UserDefaults.standard.set(worldRulesAccepted, forKey: "kode.worldRulesAccepted")
        UserDefaults.standard.set(Array(ownedSparkItems), forKey: "kode.ownedSparkItems")
        backupRev = serverRev
    }

    func scheduleBackupSync(immediate: Bool) {
        guard onboarded, !vault.storeUnreadable, backupRestoreCompleted else { return }
        backupDebounceTask?.cancel()
        backupDebounceTask = Task { @MainActor [weak self] in
            guard let self else { return }
            if !immediate {
                let sinceLast = Date().timeIntervalSince(self.lastBackupUploadAt)
                let delaySeconds = max(20.0, 30.0 - sinceLast)
                try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
                guard !Task.isCancelled else { return }
            }
            _ = await self.syncBackupToServer(isSignOut: false)
        }
    }

    func syncBackupInBackground() {
        guard onboarded, !vault.storeUnreadable, backupRestoreCompleted else { return }
        var bgID: UIBackgroundTaskIdentifier = .invalid
        bgID = UIApplication.shared.beginBackgroundTask(withName: "kode.vault.backup") {
            if bgID != .invalid {
                UIApplication.shared.endBackgroundTask(bgID)
                bgID = .invalid
            }
        }
        Task { @MainActor [weak self] in
            _ = await self?.syncBackupToServer(isSignOut: false)
            if bgID != .invalid {
                UIApplication.shared.endBackgroundTask(bgID)
                bgID = .invalid
            }
        }
    }

    func syncBackupToServer(isSignOut: Bool, forceReupload: Bool = false) async -> Bool {
        if isSignOut {
            backupDebounceTask?.cancel()
            backupDebounceTask = nil
        }
        if let running = activeBackupTask {
            if !isSignOut {
                backupSyncNeedsFollowUp = true
                return false
            }
            _ = await running.value
        }

        let task = Task<Bool, Never> { @MainActor [weak self] in
            guard let self else { return false }
            return await self.performBackupUpload(isSignOut: isSignOut, forceReupload: forceReupload)
        }
        activeBackupTask = task
        let outcome = await task.value
        if activeBackupTask == task {
            activeBackupTask = nil
        }
        if !isSignOut && backupSyncNeedsFollowUp {
            backupSyncNeedsFollowUp = false
            scheduleBackupSync(immediate: false)
        }
        return outcome
    }

    private func performBackupUpload(isSignOut: Bool, forceReupload: Bool) async -> Bool {
        guard let username = UserDefaults.standard.string(forKey: "kode.username"),
              let normalized = AccountUsername.normalize(username) else {
            return false
        }
        let summary = currentBackupStateSummary()
        guard VaultBackupGuard.canAutoUpload(summary: summary, knownServerRev: backupRev, isSignOut: isSignOut) else {
            return false
        }
        guard let resolved = resolveBackupKey(username: normalized) else { return false }

        let payload = buildCloudBackupPayload(username: normalized)
        let digest = payload.contentDigest()
        if VaultBackupGuard.shouldSkipUpload(
            currentDigest: digest,
            lastUploadedDigest: lastBackupDigest,
            knownServerRev: backupRev,
            forceReupload: forceReupload
        ) {
            return true
        }

        guard let sealed = try? sealBackupPayload(payload, username: normalized, mode: resolved.mode, rootKey: resolved.key) else {
            return false
        }

        let result = await AccountClient.putBackup(
            blob: sealed,
            expectedRev: backupRev,
            force: false,
            mode: resolved.mode
        )
        switch result {
        case .ok(let rev):
            backupRev = rev
            lastBackupDigest = digest
            lastBackupUploadAt = Date()
            return true
        case .conflict(let serverRev):
            // Never blindly overwrite a newer server revision: fetch, decrypt, merge, then upload merged state.
            guard let fetched = await AccountClient.getBackup(),
                  fetched.exists,
                  let serverBlob = fetched.blob,
                  let opened = openCloudBackupBlob(serverBlob, username: normalized) else {
                if serverRev > backupRev { backupRev = serverRev }
                return false
            }
            let merged = SecureVault.CloudBackupPayload.merged(local: payload, server: opened.payload)
            applyCloudBackup(merged, serverRev: fetched.rev)
            persist()

            let serverDigest = opened.payload.contentDigest()
            let mergedDigest = merged.contentDigest()
            if mergedDigest == serverDigest && opened.mode == resolved.mode {
                lastBackupDigest = mergedDigest
                return true
            }
            guard let mergedSealed = try? sealBackupPayload(merged, username: normalized, mode: resolved.mode, rootKey: resolved.key) else {
                return false
            }
            let retry = await AccountClient.putBackup(
                blob: mergedSealed,
                expectedRev: fetched.rev,
                force: false,
                mode: resolved.mode
            )
            if case .ok(let rev) = retry {
                backupRev = rev
                lastBackupDigest = mergedDigest
                lastBackupUploadAt = Date()
                return true
            }
            return false
        case .failed:
            return false
        }
    }

    func addFriend(username: String) async {
        guard let normalized = AccountUsername.normalize(username) else {
            toast = "KODE ADI geçersiz"
            return
        }
        if normalized == UserDefaults.standard.string(forKey: "kode.username") {
            toast = "Bu sizin KODE ADI’nız"
            return
        }
        guard let json = await AccountClient.lookup(username: normalized),
              let agreementB64 = json["agreementPub"] as? String,
              let signingB64 = json["signingPub"] as? String,
              let agreement = Data(base64Encoded: agreementB64),
              let signing = Data(base64Encoded: signingB64) else {
            toast = "KODE ADI bulunamadı"
            return
        }
        let card = HandshakeCard(
            kodeID: IdentityCode.derive(from: IdentityPublic(agreement: agreement, signing: signing)),
            displayName: (json["displayName"] as? String) ?? normalized,
            avatarStyle: "anonim",
            agreementPub: agreement,
            signingPub: signing,
            inboxToken: (json["inbox"] as? String) ?? "",
            bio: nil,
            presence: nil,
            photoJPEG: nil,
            avatarHidden: false,
            aboutHidden: false
        )
        saveHandshakeContact(card)
        if let idx = contacts.firstIndex(where: { $0.id == card.kodeID }) {
            contacts[idx].username = normalized
            if contacts[idx].friendship == "friends" {
                contacts[idx].chatHidden = false
                toast = "Sohbet yeniden açıldı"
            } else {
                contacts[idx].friendship = "pendingOut"
                contacts[idx].chatHidden = true
                sendFriendRequest(to: contacts[idx])
                toast = "Arkadaşlık isteği gönderildi"
            }
        }
        persist()
    }

    func acceptFriend(_ contact: Contact) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].friendship = "friends"
        contacts[idx].chatHidden = false
        persist()
        guard FriendshipRepair.canShowAccepted(persistedFriendship: contacts[idx].friendship) else { return }
        sendFriendIntro(to: contacts[idx])
        transmit(kind: .friendAccept, body: Data("ok".utf8), to: contacts[idx], replyTo: nil, messageID: nil)
        feedActivity.removeAll { $0.kind == "friend" && $0.actorID == contact.id }
        persist()
        toast = "Arkadaş oldunuz"
    }

    func resendFriendRequest(_ contact: Contact) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        friendRepairIDs.remove(contact.id)
        Task { @MainActor in
            if !contacts[idx].username.isEmpty {
                await refreshFriendKeys(username: contacts[idx].username, contactID: contact.id)
            }
            guard let live = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
            sendFriendRequest(to: contacts[live])
            persist()
            toast = "Arkadaşlık isteği yeniden gönderildi"
        }
    }

    var shouldShowDecryptNotice: Bool {
        guard decryptNotice == FailedEnvelope.notice else { return decryptNotice != nil }
        return friendRepairVisibleIDs.contains { friendshipNeedsRepair($0) }
    }

    func friendshipNeedsRepair(_ contactID: String) -> Bool {
        guard friendRepairVisibleIDs.contains(contactID) else { return false }
        return FriendshipRepair.shouldSurfaceRepair(
            decryptStillFailing: friendRepairIDs.contains(contactID),
            messagingWorks: messagingWorks(with: contactID)
        )
    }

    private func messagingWorks(with contactID: String) -> Bool {
        if lastPeerTrafficAt[contactID] != nil { return true }
        if messages.contains(where: {
            $0.contactID == contactID && (!$0.outgoing || $0.status == .delivered || $0.status == .read)
        }) {
            return true
        }
        if calls.contains(where: { $0.contactID == contactID && !$0.missed }) { return true }
        return activeCall?.contactID == contactID || incomingCall?.contactID == contactID
    }

    private func notePeerTraffic(_ contactID: String) {
        lastPeerTrafficAt[contactID] = Date()
        if messagingWorks(with: contactID) {
            friendRepairIDs.remove(contactID)
            friendRepairVisibleIDs.remove(contactID)
            if decryptNotice == FailedEnvelope.notice { decryptNotice = nil }
        }
    }

    func declineFriend(_ contact: Contact) {
        contacts.removeAll { $0.id == contact.id }
        sessions[contact.id] = nil
        feedActivity.removeAll { $0.kind == "friend" && $0.actorID == contact.id }
        persist()
    }

    func completeOnboarding() {
        if ProfileNickname.needsFill(profile.displayName) {
            profile.displayName = ProfileNickname.generated(username: ownUsername, salt: Int.random(in: 0...2))
        }
        profile.notes = ProfileNotes.sanitized(profile.notes, bio: profile.bio)
        profile.bio = ProfileNotes.shown(notes: profile.notes, selected: profile.selectedNoteIndex, bio: profile.bio)
        profile.presence = .online
        profile.statusText = profile.presence.turkishLabel
        if let req = profile.avatarPreset.requiredStoreItemID, !ownedSparkItems.contains(req) {
            profile.avatarPreset = .classicOne
        }
        profile.avatarSymbol = profile.avatarPreset.symbol
        profile.setupComplete = true
        onboarded = true
        persist()
        broadcastProfile()
        refreshWelcomeSparkReward()
    }

    private var welcomeSparkKey: String {
        let name = UserDefaults.standard.string(forKey: "kode.username") ?? kodeID
        return "kode.welcomeSpark.\(name)"
    }

    func presentClassicSparkQuestReward() {
        let seen = UserDefaults.standard.bool(forKey: welcomeSparkKey + ".seen")
        guard !seen else { return }
        UserDefaults.standard.set(true, forKey: welcomeSparkKey + ".pending")
        refreshWelcomeSparkReward()
    }

    func refreshWelcomeSparkReward() {
        let pending = UserDefaults.standard.bool(forKey: welcomeSparkKey + ".pending")
        let seen = UserDefaults.standard.bool(forKey: welcomeSparkKey + ".seen")
        let owned = ownedSparkItems.contains(SparkStoreCatalog.sparkAvatarItemID)
        showWelcomeSparkReward = onboarded && pending && !seen && owned
    }

    func claimWelcomeClassicSpark() {
        guard ownedSparkItems.contains(SparkStoreCatalog.sparkAvatarItemID) else {
            showWelcomeSparkReward = false
            return
        }
        equipSparkAvatar()
        UserDefaults.standard.set(true, forKey: welcomeSparkKey + ".seen")
        UserDefaults.standard.set(false, forKey: welcomeSparkKey + ".pending")
        showWelcomeSparkReward = false
    }

    func updateProfile(_ mutate: (inout ProfileState) -> Void) {
        mutate(&profile)
        profile.statusText = profile.presence.turkishLabel
        profile.avatarSymbol = profile.avatarPreset.symbol
        persist()
        broadcastProfile()
    }

    private var lastProfileBroadcast = Date.distantPast
    private var lastBroadcastPresence: PresenceStatus?

    func broadcastProfile(force: Bool = true) {
        if !force, Date().timeIntervalSince(lastProfileBroadcast) < 90, lastBroadcastPresence == profile.presence {
            return
        }
        lastProfileBroadcast = Date()
        lastBroadcastPresence = profile.presence
        let outgoingPhoto: Data? = force ? (profileThumbnail() ?? Data()) : nil
        let shared = profile.sharedProfile(
            photoJPEG: outgoingPhoto,
            shareAvatar: settings.shareAvatar,
            shareAbout: settings.shareAbout,
            hideNowPlaying: settings.hideNowPlaying,
            hideLastSeen: settings.hideLastSeen,
            ownedSparkItems: ownedSparkItems
        )
        guard let data = try? JSONEncoder().encode(shared) else { return }
        for contact in contacts where !contact.blocked {
            transmit(kind: .profile, body: data, to: contact, replyTo: nil, messageID: nil, ephemeral: !force)
        }
        publishMemberAvatars()
    }

    func publishMemberAvatars() {
        let card = MemberAvatarWire(
            id: kodeID,
            preset: profile.avatarPreset.rawValue,
            frame: profile.effectiveAvatarFrame,
            photoB64: settings.shareAvatar ? (profileThumbnail()?.base64EncodedString() ?? "") : nil
        )
        guard let data = try? JSONEncoder().encode(card), let text = String(data: data, encoding: .utf8) else { return }
        for group in groups {
            sendThreadPayload(threadID: "g:\(group.id)", mailbox: group.mailbox, key: group.key, retention: group.retention, text: text, replyTo: nil, kind: "avatar", groupID: group.id, storeLocal: false)
        }
        for alan in alanlar {
            for room in alan.rooms where room.kind != "voice" {
                let key = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id)
                sendThreadPayload(threadID: CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id), mailbox: alanRoomMailbox(alan: alan, roomID: room.id), key: key, retention: room.retention, text: text, replyTo: nil, kind: "avatar", alanID: alan.id, roomID: room.id, storeLocal: false)
            }
        }
    }

    func applyMemberAvatar(_ wire: MemberAvatarWire) {
        memberAvatarPreset[wire.id] = wire.preset
        if let frame = wire.frame { memberAvatarFrame[wire.id] = frame } else { memberAvatarFrame.removeValue(forKey: wire.id) }
        if SparkStoreCatalog.isSparkPremiumPreset(wire.preset) {
            if let old = memberAvatarFiles[wire.id] { vault.deleteBlob(old) }
            memberAvatarFiles.removeValue(forKey: wire.id)
        } else if let b64 = wire.photoB64 {
            if b64.isEmpty {
                if let old = memberAvatarFiles[wire.id] { vault.deleteBlob(old) }
                memberAvatarFiles.removeValue(forKey: wire.id)
            } else if let data = Data(base64Encoded: b64), !data.isEmpty {
                if let old = memberAvatarFiles[wire.id] { vault.deleteBlob(old) }
                memberAvatarFiles[wire.id] = vault.writeBlob(data, name: "member-\(wire.id).jpg")
            }
        }
        UserDefaults.standard.set(memberAvatarFiles, forKey: "kode.memberAvatarFiles")
        UserDefaults.standard.set(memberAvatarPreset, forKey: "kode.memberAvatarPreset")
        UserDefaults.standard.set(memberAvatarFrame, forKey: "kode.memberAvatarFrame")
        objectWillChange.send()
    }

    func applySharedProfile(_ shared: SharedProfile, from contact: Contact) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        applySharedProfile(shared, at: idx)
        persist()
    }

    private func applySharedProfile(_ shared: SharedProfile, at idx: Int) {
        applySharedProfile(shared, to: &contacts[idx])
    }

    private func applySharedProfile(_ shared: SharedProfile, to contact: inout Contact) {
        if !shared.displayName.isEmpty {
            contact.displayName = shared.displayName
        }
        contact.avatarHidden = shared.avatarHidden
        contact.aboutHidden = shared.aboutHidden
        if shared.avatarHidden {
            if let file = contact.photoFile { vault.deleteBlob(file) }
            contact.photoFile = nil
            contact.avatarPreset = "anonim"
            contact.profileCoverStyle = nil
            contact.profileCoverEnabled = false
            contact.callWallpaperStyle = nil
            contact.callWallpaperEnabled = false
        } else {
            if let style = shared.avatarStyle, !style.isEmpty {
                contact.avatarPreset = style
            }
            contact.avatarFrame = shared.avatarFrame ?? AvatarPreset.parse(contact.avatarPreset).frameID
            if let frame = shared.avatarFrame, !frame.isEmpty {
                contact.mistikFrameStyle = frame
            }
            if let animated = shared.avatarAnimated {
                contact.avatarAnimated = animated
            }
            if let coverEnabled = shared.profileCoverEnabled {
                contact.profileCoverEnabled = coverEnabled
            } else {
                contact.profileCoverEnabled = SparkStoreCatalog.isSparkCharacterPreset(contact.avatarPreset)
            }
            if let coverStyle = shared.profileCoverStyle, !coverStyle.isEmpty {
                contact.profileCoverStyle = coverStyle
            } else if !SparkStoreCatalog.isSparkCharacterPreset(contact.avatarPreset) {
                contact.profileCoverStyle = nil
            }
            if let callEnabled = shared.callWallpaperEnabled {
                contact.callWallpaperEnabled = callEnabled
            } else {
                contact.callWallpaperEnabled = SparkStoreCatalog.isSparkCharacterPreset(contact.avatarPreset)
            }
            if let callStyle = shared.callWallpaperStyle, !callStyle.isEmpty {
                contact.callWallpaperStyle = callStyle
            } else if !SparkStoreCatalog.isSparkCharacterPreset(contact.avatarPreset) {
                contact.callWallpaperStyle = nil
            }
            if SparkStoreCatalog.isSparkPremiumPreset(contact.avatarPreset) {
                if let old = contact.photoFile { vault.deleteBlob(old) }
                contact.photoFile = nil
            } else if let jpeg = shared.photoJPEG {
                if jpeg.isEmpty {
                    if let old = contact.photoFile { vault.deleteBlob(old) }
                    contact.photoFile = nil
                } else {
                    if let old = contact.photoFile { vault.deleteBlob(old) }
                    contact.photoFile = vault.writeBlob(jpeg, name: "peer-\(contact.id).jpg")
                }
            }
        }
        if shared.aboutHidden {
            contact.bio = ""
            contact.statusText = ""
            contact.nowPlaying = nil
        } else {
            contact.bio = shared.bio ?? contact.bio
            if let raw = shared.presence, let presence = PresenceStatus(rawValue: raw) {
                contact.presence = presence
            }
            contact.statusText = contact.presenceLine
            contact.nowPlaying = shared.nowPlaying
            if settings.hideLastSeen {
                contact.lastSeenAt = nil
            } else if let stamp = shared.lastSeen {
                contact.lastSeenAt = Date(timeIntervalSince1970: stamp)
            } else {
                contact.lastSeenAt = Date()
            }
        }
    }

    func applyLocalNowPlaying(_ track: NowPlayingTrack?) {
        let previous = profile.nowPlaying
        profile.nowPlaying = track
        persist()
        if previous != track {
            broadcastProfile()
        }
    }

    func relayGet(path: String, query: [String: String] = [:]) async -> [String: Any]? {
        await relay.getJSON(path: path, query: query)
    }

    func resolveSongLink(_ raw: String) async -> NowPlayingTrack? {
        guard let json = await relayGet(path: "/v1/now-playing/oembed", query: ["url": raw]),
              let title = json["title"] as? String, !title.isEmpty
        else { return nil }
        return NowPlayingTrack(
            title: title,
            artist: json["artist"] as? String ?? "",
            source: json["source"] as? String ?? "link",
            url: json["url"] as? String ?? raw
        )
    }

    func sendFeedVideo(_ card: FeedVideoCard, to contact: Contact) {
        guard let data = try? JSONEncoder().encode(card), let json = String(data: data, encoding: .utf8) else { return }
        let now = Date()
        let message = ChatMessage(
            id: UUID().uuidString,
            contactID: contact.id,
            kind: .feedVideo,
            text: card.title,
            audioFile: nil,
            mediaFile: nil,
            outgoing: true,
            createdAt: now,
            expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
            status: .sending,
            replyTo: nil,
            reaction: nil,
            listened: true,
            collapsed: false,
            payloadJSON: json
        )
        messages.append(message)
        persist()
        transmit(kind: .feedVideo, body: data, to: contact, replyTo: nil, messageID: message.id)
    }

    func displayName(for contact: Contact) -> String {
        let live = contacts.first(where: { $0.id == contact.id }) ?? contact
        return live.shownName
    }

    func applyProfileCard(_ card: ProfileCard?, from contact: Contact) {
        guard let card else { return }
        applySharedProfile(
            SharedProfile(
                displayName: card.nickname,
                bio: card.note,
                presence: card.presence.rawValue,
                avatarStyle: card.avatarPreset
            ),
            from: contact
        )
    }

    func clearChat(_ contact: Contact) {
        for msg in messages where msg.contactID == contact.id {
            if let file = msg.audioFile { vault.deleteBlob(file) }
            if let file = msg.mediaFile { vault.deleteBlob(file) }
        }
        messages.removeAll { $0.contactID == contact.id }
        persist()
    }

    func deleteChat(_ contact: Contact) {
        clearChat(contact)
        if let idx = contacts.firstIndex(where: { $0.id == contact.id }) {
            contacts[idx].chatHidden = true
        }
        persist()
    }

    func deleteAllChats() {
        for contact in contacts where contact.friendship == "friends" {
            clearChat(contact)
            if let idx = contacts.firstIndex(where: { $0.id == contact.id }) {
                contacts[idx].chatHidden = true
            }
        }
        persist()
    }

    func removeContact(_ contact: Contact) {
        clearChat(contact)
        calls.removeAll { $0.contactID == contact.id }
        contacts.removeAll { $0.id == contact.id }
        sessions[contact.id] = nil
        persist()
    }

    func unhideChat(for contactID: String) {
        guard let idx = contacts.firstIndex(where: { $0.id == contactID }), contacts[idx].chatHidden else { return }
        contacts[idx].chatHidden = false
        persist()
    }

    func setHideUsername(_ contact: Contact, _ hidden: Bool) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].hideUsername = hidden
        persist()
    }

    func setArchived(_ contact: Contact, _ archived: Bool) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].archived = archived
        persist()
    }

    func setGroupArchived(_ group: KodeGroup, _ archived: Bool) {
        guard let idx = groups.firstIndex(where: { $0.id == group.id }) else { return }
        groups[idx].archived = archived
        persist()
        toast = archived ? "Grup arşivlendi" : "Grup arşivden çıkarıldı"
    }

    func setNickname(_ contact: Contact, _ nickname: String) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].localNickname = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        persist()
    }

    func setBlocked(_ contact: Contact, _ blocked: Bool) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].blocked = blocked
        persist()
        syncPushPreferencesIfNeeded()
        Task { await syncWorldBlock(contact.id, blocked: blocked) }
    }

    func setPresence(_ presence: PresenceStatus, note: String? = nil, duration: PresenceDuration = .untilChanged) {
        lastUserActivity = Date()
        profile.lastSeenAt = Date()
        profile.presence = presence
        profile.presenceManual = true
        profile.presenceExpiresAt = duration.expiry(from: Date())
        if let note {
            profile.presenceNote = PresenceRules.clampNote(note)
        }
        profile.statusText = presence.turkishLabel
        persist()
        syncPushPreferencesIfNeeded()
        broadcastProfile()
    }

    func noteUserActivity() {
        lastUserActivity = Date()
        profile.lastSeenAt = lastUserActivity
        if PresenceRules.manualExpired(expiresAt: profile.presenceExpiresAt, now: Date()) {
            profile.presenceManual = false
            profile.presenceExpiresAt = nil
        }
        let next = PresenceLifecycle.afterActivity(current: profile.presence, manual: profile.presenceManual)
        if next != profile.presence {
            profile.presence = next
            profile.statusText = next.turkishLabel
            persist()
            broadcastProfile()
        }
    }

    private func startPresenceLifecycle() {
        presenceTimer?.invalidate()
        presenceTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshPresenceLifecycle() }
        }
        startHeartbeat()
        refreshPresenceLifecycle()
    }

    private func startHeartbeat() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 180, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.appIsActive, self.onboarded else { return }
                self.profile.lastSeenAt = Date()
                self.broadcastProfile(force: false)
            }
        }
    }

    private func refreshPresenceLifecycle() {
        guard onboarded else { return }
        if Date().timeIntervalSince(presenceClock) >= 60 {
            presenceClock = Date()
        }
        if PresenceRules.manualExpired(expiresAt: profile.presenceExpiresAt, now: Date()) {
            profile.presenceManual = false
            profile.presenceExpiresAt = nil
        }
        let idle = Date().timeIntervalSince(lastUserActivity)
        let next = PresenceLifecycle.afterIdle(
            current: profile.presence,
            idle: idle,
            manual: profile.presenceManual,
            backgrounded: !appIsActive
        )
        if next != profile.presence {
            profile.presence = next
            profile.statusText = next.turkishLabel
            persist()
            broadcastProfile()
        }
        var changed = false
        for idx in contacts.indices {
            let shown = contacts[idx].displayedPresence
            if contacts[idx].statusText != shown.turkishLabel, !contacts[idx].aboutHidden {
                contacts[idx].statusText = contacts[idx].presenceLine
                changed = true
            }
        }
        if changed { persist() }
    }

    var activeContacts: [Contact] {
        let live = contacts.filter { !$0.archived && !$0.chatHidden && $0.friendship == "friends" }
        let pinned = pinnedChatIDs.compactMap { id in live.first(where: { $0.id == id }) }
        let rest = live.filter { !pinnedChatIDs.contains($0.id) }
        return pinned + rest
    }

    var missedCallCount: Int {
        calls.filter(\.missed).count
    }

    var chatsUnreadTotal: Int {
        activeContacts.reduce(0) { $0 + unreadCount(for: $1.id) }
            + groups.reduce(0) { $0 + unreadCount(for: "g:\($1.id)") }
    }

    var alanUnreadTotal: Int {
        alanlar.reduce(0) { $0 + alanUnreadCount($1) }
    }

    func alanUnreadCount(_ alan: KodeAlan) -> Int {
        alan.rooms.reduce(0) { $0 + unreadCount(for: CallChrome.alanRoomContactID(alanID: alan.id, roomID: $1.id)) }
    }

    func roomUnreadCount(alanID: String, roomID: String) -> Int {
        unreadCount(for: CallChrome.alanRoomContactID(alanID: alanID, roomID: roomID))
    }

    func refreshAppBadge() {
        let total = chatsUnreadTotal + alanUnreadTotal
        UNUserNotificationCenter.current().setBadgeCount(total)
    }

    func togglePin(_ threadID: String) {
        if let idx = pinnedChatIDs.firstIndex(of: threadID) {
            pinnedChatIDs.remove(at: idx)
        } else if ChatPinPolicy.canPin(currentCount: pinnedChatIDs.count, alreadyPinned: false) {
            pinnedChatIDs.append(threadID)
        } else {
            toast = "En fazla 3 sohbet sabitlenebilir"
        }
        persistChatPrefs()
    }

    func muteChat(_ threadID: String, option: String) {
        let value = ChatMute.until(option: option)
        mutedUntil[threadID] = value.forever ? Date.distantFuture : value.until
        persistChatPrefs()
        syncPushPreferencesIfNeeded()
    }

    func isChatMuted(_ threadID: String) -> Bool {
        ChatMute.isMuted(until: mutedUntil[threadID], forever: mutedUntil[threadID] == Date.distantFuture)
    }

    private func persistChatPrefs() {
        UserDefaults.standard.set(pinnedChatIDs, forKey: "kode.pins")
        UserDefaults.standard.set(Array(nudgeMutedChatIDs), forKey: "kode.nudgeMutes")
        let raw = mutedUntil.mapValues { $0.timeIntervalSince1970 }
        UserDefaults.standard.set(raw, forKey: "kode.mutes")
        let reads = chatLastRead.mapValues { $0.timeIntervalSince1970 }
        UserDefaults.standard.set(reads, forKey: "kode.chatLastRead")
    }

    func loadChatPrefs() {
        pinnedChatIDs = UserDefaults.standard.stringArray(forKey: "kode.pins") ?? []
        nudgeMutedChatIDs = Set(UserDefaults.standard.stringArray(forKey: "kode.nudgeMutes") ?? [])
        if let raw = UserDefaults.standard.dictionary(forKey: "kode.mutes") as? [String: Double] {
            mutedUntil = raw.mapValues { Date(timeIntervalSince1970: $0) }
        }
        if let raw = UserDefaults.standard.dictionary(forKey: "kode.chatLastRead") as? [String: Double] {
            chatLastRead = raw.mapValues { Date(timeIntervalSince1970: $0) }
        } else {
            var seeded: [String: Date] = [:]
            for message in messages {
                let stamp = message.createdAt
                if let existing = seeded[message.contactID] {
                    seeded[message.contactID] = max(existing, stamp)
                } else {
                    seeded[message.contactID] = stamp
                }
            }
            chatLastRead = seeded
            persistChatPrefs()
        }
    }
    var archivedContacts: [Contact] { contacts.filter(\.archived) }
    var activeGroups: [KodeGroup] {
        groups.filter { !$0.archived }.sorted { lhs, rhs in
            let lp = pinnedChatIDs.contains("g:\(lhs.id)")
            let rp = pinnedChatIDs.contains("g:\(rhs.id)")
            if lp != rp { return lp }
            let ld = messages(for: "g:\(lhs.id)").last?.createdAt ?? lhs.createdAt
            let rd = messages(for: "g:\(rhs.id)").last?.createdAt ?? rhs.createdAt
            return ld > rd
        }
    }
    var archivedGroups: [KodeGroup] { groups.filter(\.archived) }
    var totalArchivedChatsCount: Int { archivedContacts.count + archivedGroups.count }
    var archivedUnreadTotal: Int {
        archivedContacts.reduce(0) { $0 + unreadCount(for: $1.id) }
            + archivedGroups.reduce(0) { $0 + unreadCount(for: "g:\($1.id)") }
    }
    var blockedContacts: [Contact] { contacts.filter(\.blocked) }

    func ensureDemoPeer() {
        if contacts.contains(where: { $0.isDemo }) { return }
        let peer = LocalIdentity.generate()
        demoPeer = peer
        persistDemoPeer(peer)
        let contact = Contact(
            id: peer.kodeID,
            displayName: "Deneme Kişisi",
            statusText: "Tek cihaz döngüsü",
            agreementPub: peer.publicIdentity.agreement,
            signingPub: peer.publicIdentity.signing,
            verified: true,
            blockedUnknown: false,
            isDemo: true
        )
        contacts.append(contact)
        _ = session(for: contact, initiator: true)
        persist()
    }

    func ensureDestroyScreenshotDemo() {
        onboarded = true
        locked = false
        profile.displayName = "Kaan"
        profile.setupComplete = true
        UserDefaults.standard.set("kaan", forKey: "kode.username")
        selectedTab = 3
    }

    func ensureAlanScreenshotDemo() {
        onboarded = true
        locked = false
        profile.displayName = "Kaan"
        profile.setupComplete = true
        selectedTab = 2
        if alanlar.contains(where: { $0.name == "Kod Ekibi" }) {
            pendingOpenAlanID = alanlar.first(where: { $0.name == "Kod Ekibi" })?.id
            if ProcessInfo.processInfo.arguments.contains("-KODEAlanChatDemo") {
                pendingOpenRoomID = "room-genel"
            }
            if ProcessInfo.processInfo.arguments.contains("-KODEAlanSettingsDemo") {
                pendingAlanSettingsID = pendingOpenAlanID
            }
            return
        }
        let members = [
            GroupMember(id: kodeID, role: .admin, displayName: "Kaan", signingPub: identity.publicIdentity.signing),
            GroupMember(id: "demo-ayse", role: .admin, displayName: "Ayşe"),
            GroupMember(id: "demo-deniz", role: .member, displayName: "Deniz"),
            GroupMember(id: "demo-mert", role: .member, displayName: "Mert"),
            GroupMember(id: "demo-ece", role: .member, displayName: "Ece"),
        ]
        let rooms = [
            KodeAlanRoom(id: "room-genel", name: "genel", kind: "text"),
            KodeAlanRoom(id: "room-duyuru", name: "duyurular", kind: "text"),
            KodeAlanRoom(id: "room-tasarim", name: "tasarım", kind: "text"),
            KodeAlanRoom(id: "room-sohbet", name: "Sohbet", kind: "voice"),
        ]
        let alan = KodeAlan(
            id: "alan-kod-ekibi",
            name: "Kod Ekibi",
            detail: "Tasarım, yayın ve oda sohbeti.",
            key: GroupCrypto.freshKey(),
            inviteCode: "kod123",
            members: members,
            rooms: rooms,
            createdAt: Date()
        )
        alanlar.insert(alan, at: 0)
        let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: "room-genel")
        let now = Date()
        func meta(_ id: String, _ name: String) -> String {
            let data = (try? JSONEncoder().encode(GroupSenderMeta(senderID: id, senderName: name))) ?? Data()
            return String(data: data, encoding: .utf8) ?? ""
        }
        let samples: [(String, String, String, Bool, TimeInterval)] = [
            ("m1", "demo-ayse", "Ayşe", false, -420),
            ("m2", "demo-ayse", "Ayşe", false, -400),
            ("m3", "demo-deniz", "Deniz", false, -240),
            ("m4", kodeID, "Kaan", true, -180),
            ("m5", "demo-mert", "Mert", false, -90),
            ("m6", "demo-mert", "Mert", false, -70),
        ]
        let texts = [
            "Sabah derlemesi yeşil, TestFlight’a hazırız.",
            "Alan odalarını da yeni düzene çekelim.",
            "Ben #genel’deyim, ses odasına da bakacağım.",
            "Tamam, pinlediğim notu üste koydum.",
            "Sohbet odasında iki kişiyiz.",
            "Katılmak isteyen yazsın.",
        ]
        for (index, sample) in samples.enumerated() {
            messages.append(
                ChatMessage(
                    id: sample.0,
                    contactID: thread,
                    kind: .text,
                    text: texts[index],
                    audioFile: nil,
                    mediaFile: nil,
                    outgoing: sample.3,
                    createdAt: now.addingTimeInterval(sample.4),
                    expiresAt: now.addingTimeInterval(20 * 3600),
                    status: .delivered,
                    replyTo: nil,
                    reaction: nil,
                    listened: true,
                    collapsed: false,
                    payloadJSON: meta(sample.1, sample.2)
                )
            )
        }
        pinnedThreadMessages[thread] = ["m4"]
        threadTyping[thread] = [(id: "demo-deniz", name: "Deniz")]
        let voiceKey = alanRoomKey(alanID: alan.id, roomID: "room-sohbet")
        demoRoomOccupancy[voiceKey] = RosterSummary(room: voiceKey, count: 2, cameras: 0, identities: ["demo-mert", "demo-ece"])
        pendingOpenAlanID = alan.id
        if ProcessInfo.processInfo.arguments.contains("-KODEAlanChatDemo") {
            pendingOpenRoomID = "room-genel"
        }
        if ProcessInfo.processInfo.arguments.contains("-KODEAlanSettingsDemo") {
            pendingAlanSettingsID = alan.id
        }
        persist()
    }

    func memberActivity(for member: GroupMember) -> String {
        if member.id == kodeID { return profile.presence.pillLabel }
        if let contact = contacts.first(where: { $0.id == member.id }) {
            if let track = contact.nowPlaying, !contact.aboutHidden { return track.line }
            if !contact.presenceNote.isEmpty { return contact.presenceNote }
            if !contact.bio.isEmpty, !contact.aboutHidden { return contact.bio }
            return contact.displayedPresence.pillLabel
        }
        switch member.displayName {
        case "Ayşe": return "Tasarım bakıyor"
        case "Deniz": return "Çevrimiçi"
        case "Mert": return "Sohbet odasında"
        case "Ece": return "Müzik dinliyor"
        default: return "Çevrimiçi"
        }
    }

    func togglePinnedThreadMessage(_ messageID: String, threadID: String) {
        var pins = pinnedThreadMessages[threadID] ?? []
        if let idx = pins.firstIndex(of: messageID) {
            pins.remove(at: idx)
        } else {
            pins.insert(messageID, at: 0)
        }
        pinnedThreadMessages[threadID] = pins
    }

    private func persistDemoPeer(_ peer: LocalIdentity) {
        KeychainStore.set(peer.agreementPrivate.rawRepresentation, account: "demo.agreement")
        KeychainStore.set(peer.signingPrivate.rawRepresentation, account: "demo.signing")
    }

    private func loadDemoPeer() -> LocalIdentity? {
        guard
            let a = KeychainStore.get("demo.agreement"),
            let s = KeychainStore.get("demo.signing"),
            let agreement = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: a),
            let signing = try? Curve25519.Signing.PrivateKey(rawRepresentation: s)
        else { return nil }
        return LocalIdentity(agreementPrivate: agreement, signingPrivate: signing)
    }

    func session(for contact: Contact, initiator: Bool) -> RatchetState {
        if let existing = sessions[contact.id] { return existing }
        let secret = (try? PairwiseSession.sharedSecret(
            myAgreementPrivate: identity.identity.agreementPrivate,
            theirAgreementPublic: contact.agreementPub
        )) ?? Data(repeating: 0, count: 32)
        let root = PairwiseSession.rootKey(
            sharedSecret: secret,
            initiatorID: initiator ? kodeID : contact.id,
            responderID: initiator ? contact.id : kodeID
        )
        let state = SymmetricRatchet.initialize(root: root, initiator: initiator)
        sessions[contact.id] = state
        return state
    }

    func safetyNumber(for contact: Contact) -> String {
        SafetyNumber.hex(local: identity.publicIdentity, remote: contact.publicIdentity)
    }

    func messages(for contactID: String) -> [ChatMessage] {
        messages.filter { $0.contactID == contactID && keepsMessage($0) }.sorted { $0.createdAt < $1.createdAt }
    }

    func keepsMessage(_ message: ChatMessage, now: Date = Date()) -> Bool {
        keptMessageIDs.contains(message.id) || !message.isExpired(now: now)
    }

    func keepMessage(_ message: ChatMessage) {
        keptMessageIDs.insert(message.id)
        UserDefaults.standard.set(Array(keptMessageIDs), forKey: "kode.keptMessages")
        toast = "Silinmeyecek"
    }

    func markStorySeen(_ id: String) {
        seenStoryIDs.insert(id)
        UserDefaults.standard.set(Array(seenStoryIDs), forKey: "kode.seenStories")
    }

    func sendGIF(_ gif: GIFItem, to contact: Contact) {
        let url = gif.previewUrl.isEmpty ? gif.mp4Url : gif.previewUrl
        sendText(url, to: contact, replyTo: nil)
    }

    func fetchGIFs(query: String) async -> [GIFItem] {
        let path = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "/v1/gifs" : "/v1/gifs"
        let queryItems = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? [:] : ["q": query]
        guard let json = await relayGet(path: path, query: queryItems),
              let raw = json["items"],
              let data = try? JSONSerialization.data(withJSONObject: raw) else { return [] }
        return (try? JSONDecoder().decode([GIFItem].self, from: data)) ?? []
    }

    func attachLinkPreview(url: String, text: String, contact: Contact, replyTo: String?) async {
        let card = await LinkPreviewFetcher.fetch(urlString: url) ?? LinkPreviewWire.Card(url: url, title: url)
        let payload = LinkPreviewWire.pack(text: text, preview: card)
        await MainActor.run {
            guard let payloadJSON = payload.flatMap({ String(data: $0, encoding: .utf8) }) else { return }
            if let idx = self.messages.lastIndex(where: { $0.contactID == contact.id && $0.outgoing && $0.text == text.trimmingCharacters(in: .whitespacesAndNewlines) }) {
                self.messages[idx].payloadJSON = payloadJSON
                self.persist()
            }
        }
    }

    func saveDraft(_ text: String, threadID: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            chatDrafts.removeValue(forKey: threadID)
        } else {
            chatDrafts[threadID] = text
        }
        UserDefaults.standard.set(chatDrafts, forKey: "kode.drafts")
    }

    func forward(_ message: ChatMessage, to contact: Contact) {
        let text = message.kind == .text ? message.text : message.text
        sendText(text, to: contact, replyTo: nil)
        haptics.softTick()
    }

    func markVerified(_ contact: Contact) {
        guard let idx = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        contacts[idx].verified = true
        contacts[idx].keyChanged = false
        persist()
    }

    static func turkishPossessive(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let last = trimmed.lowercased().last else { return "Kişinin" }
        let vowels = Array("aeıioöuü")
        let suffix: String
        switch last {
        case "a", "ı": suffix = "nın"
        case "e", "i": suffix = "nin"
        case "o", "u": suffix = "nun"
        case "ö", "ü": suffix = "nün"
        default:
            let lastVowel = trimmed.lowercased().reversed().first(where: { vowels.contains($0) }) ?? "a"
            switch lastVowel {
            case "a", "ı": suffix = "ın"
            case "e", "i": suffix = "in"
            case "o", "u": suffix = "un"
            default: suffix = "ün"
            }
        }
        return "\(trimmed)'\(suffix)"
    }

    func noteIdentityKeyChange(_ contact: Contact) {
        let now = Date()
        let name = contact.shownName
        messages.append(
            ChatMessage(
                id: UUID().uuidString,
                contactID: contact.id,
                kind: .system,
                text: "\(Self.turkishPossessive(name)) güvenlik anahtarı değişti",
                audioFile: nil,
                mediaFile: nil,
                outgoing: false,
                createdAt: now,
                expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
                status: .delivered,
                replyTo: nil,
                reaction: nil,
                listened: true,
                collapsed: false
            )
        )
    }

    func loadMedia(_ card: (id: String, key: Data, name: String)) async -> Data? {
        guard let sealed = await relay.getFeed(id: card.id) else { return nil }
        return try? GroupCrypto.open(sealed, groupKey: card.key)
    }

    func sendSparkSticker(_ sticker: SparkSticker, to contact: Contact, replyTo: String? = nil) {
        guard KODEStickerWire.canSend(pack: sticker.packID, ownedItems: ownedSparkItems) else {
            toast = "Bu çıkartmalar \(sticker.character.displayName) paketiyle açılır"
            openKODEWorld(tab: "magaza")
            return
        }
        if !isChatMuted(contact.id) {
            haptics.playSparkCharacterEffectSound(sticker.character)
        }
        sendTextPlain(KODEStickerWire.encode(sticker), to: contact, replyTo: replyTo)
    }

    func sendMistikSticker(_ sticker: MistikSticker, to contact: Contact, replyTo: String? = nil) {
        guard KODEStickerWire.canSend(pack: MistikSticker.packID, ownedItems: ownedSparkItems) else {
            toast = "Bu çıkartmalar Sparkle Mıstık paketiyle açılır"
            openKODEWorld(tab: "magaza")
            return
        }
        if !isChatMuted(contact.id) {
            haptics.playMistikEffectSound()
        }
        sendTextPlain(KODEStickerWire.encode(sticker), to: contact, replyTo: replyTo)
    }

    func sendText(_ text: String, to contact: Contact, replyTo: String?) {
        destructListenedVoiceIfNeeded(contactID: contact.id, replyStarted: true)
        if let quote = pendingFeedQuote, pendingOpenChatID == contact.id || activeChatID == contact.id {
            sendFeedQuote(text, quote: quote, to: contact)
            pendingFeedQuote = nil
            return
        }
        sendTextPlain(text, to: contact, replyTo: replyTo)
        if settings.linkPreviews, let url = LinkPreviewDraft.firstURL(in: text), !text.contains("\n\n") {
            Task { await self.attachLinkPreview(url: url, text: text, contact: contact, replyTo: replyTo) }
        }
    }

    func sendTextPlain(_ text: String, to contact: Contact, replyTo: String?, payloadJSON: String? = nil, suppressPush: Bool = false) {
        let trimmed = MSNShortcuts.convert(text.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !trimmed.isEmpty else { return }
        if contacts.first(where: { $0.id == contact.id })?.blocked == true {
            toast = "Bu kişi engelli"
            return
        }
        let now = Date()
        var message = ChatMessage(
            id: UUID().uuidString,
            contactID: contact.id,
            kind: .text,
            text: trimmed,
            audioFile: nil,
            mediaFile: nil,
            outgoing: true,
            createdAt: now,
            expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
            status: .sending,
            replyTo: replyTo,
            reaction: nil,
            listened: true,
            collapsed: false,
            payloadJSON: payloadJSON
        )
        messages.append(message)
        persist()
        noteUserActivity()
        haptics.softTick()
        SparkSignatureEngine.shared.playSendTick()
        let sendStarted = Date()
        let body = payloadJSON.flatMap { Data($0.utf8) } ?? Data(trimmed.utf8)
        transmit(kind: .text, body: body, to: contact, replyTo: replyTo, messageID: message.id, suppressPush: suppressPush)
        DeliveryMetrics.mark("ui-send-text", startedAt: sendStarted, detail: relay.transportName)
        sendActivity(.idle, to: contact)
        if contact.isDemo {
            typingContactID = contact.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                self.typingContactID = nil
                self.receiveDemo(kind: .text, body: Data("Demo yankı: \(trimmed)".utf8), from: contact)
            }
        }
    }

    func sendVoice(_ data: Data, to contact: Contact, duration: TimeInterval = 0, waveform: [Float] = [], replyTo: String? = nil) {
        destructListenedVoiceIfNeeded(contactID: contact.id, replyStarted: true)
        let now = Date()
        let name = vault.writeBlob(data, name: "voice-\(UUID().uuidString).m4a")
        let resolvedDuration = duration > 0 ? duration : HapticsAudio.duration(of: data)
        let message = ChatMessage(
            id: UUID().uuidString,
            contactID: contact.id,
            kind: .voice,
            text: "Sesli not",
            audioFile: name,
            mediaFile: nil,
            outgoing: true,
            createdAt: now,
            expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
            status: .sending,
            replyTo: replyTo,
            reaction: nil,
            listened: false,
            collapsed: false,
            duration: resolvedDuration,
            waveform: waveform.isEmpty ? VoiceNoteFormat.fallbackBars(seed: name) : waveform
        )
        messages.append(message)
        persist()
        SparkSignatureEngine.shared.playSendTick()
        transmit(kind: .voice, body: data, to: contact, replyTo: replyTo, messageID: message.id)
        sendActivity(.idle, to: contact)
        if contact.isDemo {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.receiveDemo(kind: .voice, body: data, from: contact)
            }
        }
    }

    func nudgeDecision(for chatID: String, now: Date = Date()) -> NudgePolicy.Decision {
        NudgePolicy.evaluate(sentAt: nudgeSentAt[chatID] ?? [], now: now)
    }

    func isNudgeMuted(_ chatID: String) -> Bool {
        nudgeMutedChatIDs.contains(chatID)
    }

    func setNudgeMuted(_ chatID: String, muted: Bool) {
        if muted {
            nudgeMutedChatIDs.insert(chatID)
        } else {
            nudgeMutedChatIDs.remove(chatID)
        }
        UserDefaults.standard.set(Array(nudgeMutedChatIDs), forKey: "kode.nudgeMutes")
        syncPushPreferencesIfNeeded()
    }

    func sendNudge(to contact: Contact) {
        guard usesSparkAvatar() else { return }
        guard settings.nudgeEnabled else { return }
        let decision = nudgeDecision(for: contact.id)
        guard decision.allowed else {
            toast = "Lightning \(NudgePolicy.countdownLabel(decision.retryAfter)) sn sonra"
            return
        }
        let now = Date()
        nudgeSentAt[contact.id, default: []].append(now)
        lastNudgeAt[contact.id] = now
        noteUserActivity()
        nudgeBurst = nil
        emojiFX = nil
        if let senderChar = activeSparkCharacter {
            SparkSignatureEngine.shared.playSparkla(character: senderChar)
            playClassicNudge(spark: true, mistik: senderChar == .mistik, character: senderChar, from: contact)
        } else {
            SparkSignatureEngine.shared.playSparkla(character: nil)
            playClassicNudge(spark: true, mistik: false, from: contact)
        }
        messages.append(
            ChatMessage(
                id: UUID().uuidString,
                contactID: contact.id,
                kind: .nudge,
                text: "⚡ Lightning gönderdin",
                audioFile: nil,
                mediaFile: nil,
                outgoing: true,
                createdAt: now,
                expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
                status: .sending,
                replyTo: nil,
                reaction: nil,
                listened: true,
                collapsed: false
            )
        )
        if let id = messages.last?.id {
            transmit(kind: .nudge, body: Data("nudge".utf8), to: contact, replyTo: nil, messageID: id)
        }
        persist()
        if contact.isDemo {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                self.receiveDemo(kind: .nudge, body: Data("nudge".utf8), from: contact)
            }
        }
    }

    func sendVideoNote(_ mp4: Data, duration: TimeInterval, viewOnce: Bool, to contact: Contact, replyTo: String? = nil) {
        guard mp4.count <= 900_000 else {
            toast = "Video not çok büyük"
            return
        }
        let wire = VideoNoteWire(viewOnce: viewOnce, duration: min(10, duration), mp4: mp4)
        let body = wire.encode()
        let now = Date()
        let name = vault.writeBlob(mp4, name: "video-\(UUID().uuidString).mp4")
        let message = ChatMessage(
            id: UUID().uuidString,
            contactID: contact.id,
            kind: viewOnce ? .viewOnceVideo : .videoNote,
            text: viewOnce ? "Tek izlenmelik video" : "Video not",
            audioFile: nil,
            mediaFile: name,
            outgoing: true,
            createdAt: now,
            expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
            status: .sending,
            replyTo: replyTo,
            reaction: nil,
            listened: false,
            collapsed: false,
            duration: wire.duration
        )
        messages.append(message)
        persist()
        transmit(kind: .videoNote, body: body, to: contact, replyTo: replyTo, messageID: message.id)
        sendActivity(.idle, to: contact)
        if contact.isDemo {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.receiveDemo(kind: .videoNote, body: body, from: contact)
            }
        }
    }

    func sendActivity(_ state: TypingState, to contact: Contact) {
        guard settings.typingIndicator else { return }
        guard ActivitySignal.shouldEmit(presence: profile.presence.rawValue, invisible: profile.presence == .invisible) else { return }
        if state != .idle, !ActivitySignal.shouldSend(lastSent: lastActivitySent[contact.id]) { return }
        lastActivitySent[contact.id] = state == .idle ? nil : Date()
        transmit(kind: .typing, body: Data(state.rawValue.utf8), to: contact, replyTo: nil, messageID: nil, ephemeral: true)
    }

    func sendThreadActivity(_ state: TypingState, threadID: String, mailbox: String, key: Data) {
        guard settings.typingIndicator else { return }
        guard ActivitySignal.shouldEmit(presence: profile.presence.rawValue, invisible: profile.presence == .invisible) else { return }
        if state != .idle, !ActivitySignal.shouldSend(lastSent: lastActivitySent[threadID]) { return }
        lastActivitySent[threadID] = state == .idle ? nil : Date()
        let wire = ThreadTypingWire(threadID: threadID, senderID: kodeID, senderName: profile.displayName.isEmpty ? kodeID : profile.displayName, state: state.rawValue)
        guard let plain = try? JSONEncoder().encode(wire),
              let sealed = try? GroupCrypto.seal(plain, groupKey: key) else { return }
        relay.put(
            mailbox: mailbox,
            id: Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) })),
            blob: sealed,
            ephemeral: true
        )
    }

    func typingPreview(for threadID: String) -> String? {
        let names = threadTyping[threadID]?.map(\.name) ?? []
        if threadID.hasPrefix("g:") || threadID.hasPrefix("a:") {
            return ActivitySignal.line(names: names)
        }
        return names.isEmpty ? nil : "yazıyor…"
    }

    func sendViewOnce(imageData: Data, caption: String = "", to contact: Contact) async -> Bool {
        guard let jpeg = MediaSanitizer.feedJPEG(
            from: imageData,
            maxSide: CGFloat(ViewOncePhoto.maxSide),
            maxBytes: 900_000
        ) else {
            toast = "Fotoğraf hazırlanamadı"
            return false
        }
        let mediaKey = GroupCrypto.freshKey()
        guard let sealed = try? GroupCrypto.seal(jpeg, groupKey: mediaKey) else {
            toast = "Fotoğraf şifrelenemedi"
            return false
        }
        let mediaID = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let uploaded = await relay.putFeed(id: mediaID, kind: "media", blob: sealed)
        guard uploaded else {
            toast = "Fotoğraf yüklenemedi"
            return false
        }
        let wire = ViewOncePhotoWire(mediaID: mediaID, key: mediaKey, caption: caption.trimmingCharacters(in: .whitespacesAndNewlines))
        guard let body = try? JSONEncoder().encode(wire), ViewOncePhoto.pointerFitsEnvelope(body.count) else {
            toast = "Fotoğraf gönderilemedi"
            return false
        }
        let now = Date()
        let name = vault.writeBlob(jpeg, name: "once-\(UUID().uuidString).jpg")
        let message = ChatMessage(
            id: UUID().uuidString,
            contactID: contact.id,
            kind: .viewOncePhoto,
            text: ViewOncePhoto.bubbleLabel,
            audioFile: nil,
            mediaFile: name,
            outgoing: true,
            createdAt: now,
            expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
            status: .sending,
            replyTo: nil,
            reaction: nil,
            listened: false,
            collapsed: false,
            payloadJSON: wire.caption.isEmpty ? nil : wire.caption
        )
        messages.append(message)
        persist()
        transmit(kind: .viewOnce, body: body, to: contact, replyTo: nil, messageID: message.id)
        if contact.isDemo {
            receiveDemo(kind: .viewOnce, body: jpeg, from: contact)
        }
        return true
    }

    func sendThreadViewOnce(imageData: Data, threadID: String) async {
        guard let jpeg = MediaSanitizer.feedJPEG(
            from: imageData,
            maxSide: CGFloat(ViewOncePhoto.maxSide),
            maxBytes: 900_000
        ) else {
            toast = "Fotoğraf hazırlanamadı"
            return
        }
        let mediaKey = GroupCrypto.freshKey()
        guard let sealed = try? GroupCrypto.seal(jpeg, groupKey: mediaKey) else {
            toast = "Fotoğraf şifrelenemedi"
            return
        }
        let mediaID = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        guard await relay.putFeed(id: mediaID, kind: "media", blob: sealed) else {
            toast = "Fotoğraf yüklenemedi"
            return
        }
        let wire = ViewOncePhotoWire(mediaID: mediaID, key: mediaKey, caption: "")
        guard let body = try? JSONEncoder().encode(wire),
              let text = String(data: body, encoding: .utf8) else {
            toast = "Fotoğraf gönderilemedi"
            return
        }
        if threadID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == threadID }) {
            sendThreadPayload(threadID: threadID, mailbox: group.mailbox, key: group.key, retention: group.retention, text: text, replyTo: nil, kind: "viewOnce", groupID: group.id)
        } else if let ids = CallChrome.alanRoomIDs(from: threadID), let alan = alanlar.first(where: { $0.id == ids.alanID }) {
            let key = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: ids.roomID)
            let retention = alan.rooms.first(where: { $0.id == ids.roomID })?.retention ?? .hours24
            sendThreadPayload(threadID: threadID, mailbox: alanRoomMailbox(alan: alan, roomID: ids.roomID), key: key, retention: retention, text: text, replyTo: nil, kind: "viewOnce", alanID: alan.id, roomID: ids.roomID)
        } else {
            return
        }
        if let idx = messages.lastIndex(where: { $0.contactID == threadID && $0.outgoing && $0.text == text }) {
            messages[idx].kind = .viewOncePhoto
            messages[idx].text = ViewOncePhoto.bubbleLabel
            messages[idx].mediaFile = vault.writeBlob(jpeg, name: "once-\(UUID().uuidString).jpg")
            persist()
        }
    }

    func markVoiceListened(_ message: ChatMessage) {
        guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[idx].listened = true
        persist()
    }

    func destructListenedVoiceIfNeeded(contactID: String, replyStarted: Bool) {
        _ = contactID
        _ = replyStarted
    }

    func noteTelsizPlaybackEnded(_ messageID: String) {
        guard let message = messages.first(where: { $0.id == messageID }) else { return }
        guard message.kind == .voice || ChatRenderRules.isVoiceMedia(message.text) else { return }
        telsizPlaybackEndedAt[messageID] = Date()
        telsizReplayAt[messageID] = nil
        if !message.outgoing {
            notifyTelsizListened(message)
            scheduleTelsizDestruct(messageID)
        }
    }

    func cancelTelsizDestruct(_ messageID: String) {
        telsizDestructTasks[messageID]?.cancel()
        telsizDestructTasks[messageID] = nil
        telsizReplayAt[messageID] = Date()
    }

    private func scheduleTelsizDestruct(_ messageID: String) {
        telsizDestructTasks[messageID]?.cancel()
        telsizDestructTasks[messageID] = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(TelsizLifecycle.replayWindow * 1_000_000_000))
            guard !Task.isCancelled else { return }
            guard let ended = self.telsizPlaybackEndedAt[messageID] else { return }
            guard TelsizLifecycle.shouldDestructAfterPlayback(
                playbackEndedAt: ended,
                lastReplayAt: self.telsizReplayAt[messageID],
                now: Date()
            ) else { return }
            self.destructTelsiz(messageID)
        }
    }

    private func notifyTelsizListened(_ message: ChatMessage) {
        if message.contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == message.contactID }) {
            sendThreadPayload(threadID: message.contactID, mailbox: group.mailbox, key: group.key, retention: group.retention, text: message.id, replyTo: nil, kind: "voiceListened", groupID: group.id, targetID: message.id, storeLocal: false)
        } else if let ids = CallChrome.alanRoomIDs(from: message.contactID), let alan = alanlar.first(where: { $0.id == ids.alanID }) {
            let key = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: ids.roomID)
            let retention = alan.rooms.first(where: { $0.id == ids.roomID })?.retention ?? .hours24
            sendThreadPayload(threadID: message.contactID, mailbox: alanRoomMailbox(alan: alan, roomID: ids.roomID), key: key, retention: retention, text: message.id, replyTo: nil, kind: "voiceListened", alanID: alan.id, roomID: ids.roomID, targetID: message.id, storeLocal: false)
        } else if let contact = contacts.first(where: { $0.id == message.contactID }) {
            transmit(kind: .voiceListened, body: Data(message.id.utf8), to: contact, replyTo: nil, messageID: nil)
        }
    }

    func markSenderTelsizListened(_ messageID: String) {
        guard let idx = messages.firstIndex(where: { $0.id == messageID && $0.outgoing }) else { return }
        messages[idx].listened = true
        messages[idx].text = TelsizLifecycle.listenedCopy
        persist()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(TelsizLifecycle.replayWindow * 1_000_000_000))
            self.removeTelsizCopy(messageID)
        }
    }

    private func destructTelsiz(_ messageID: String) {
        guard let idx = messages.firstIndex(where: { $0.id == messageID }) else { return }
        collapseVoice(at: idx)
        persist()
    }

    private func removeTelsizCopy(_ messageID: String) {
        guard let idx = messages.firstIndex(where: { $0.id == messageID && $0.outgoing }) else { return }
        if let file = messages[idx].audioFile { vault.deleteBlob(file) }
        messages.remove(at: idx)
        persist()
    }

    private func collapseVoice(at idx: Int) {
        if let file = messages[idx].audioFile {
            vault.deleteBlob(file)
        }
        messages[idx].kind = .destructedVoice
        messages[idx].text = TelsizLifecycle.destroyedCopy
        messages[idx].audioFile = nil
        messages[idx].collapsed = true
        messages[idx].waveform = []
        if playingVoiceID == messages[idx].id {
            haptics.stopPlayback()
            playingVoiceID = nil
            voicePlaybackPlaying = false
        }
        haptics.softTick()
    }

    func react(_ message: ChatMessage, emoji: String) {
        guard EmojiSearch.isReaction(emoji) else { return }
        guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[idx].reaction = emoji
        persist()
        guard let contact = contacts.first(where: { $0.id == message.contactID }) else { return }
        haptics.softTick()
        let signal = ReactionSignal(messageID: message.id, emoji: emoji)
        if let data = try? JSONEncoder().encode(signal) {
            transmit(kind: .reaction, body: data, to: contact, replyTo: nil, messageID: nil)
        }
    }

    func quotedPreview(for message: ChatMessage) -> String? {
        guard let replyTo = message.replyTo,
              let original = messages.first(where: { $0.id == replyTo }) else { return nil }
        return ChatPreview.label(for: original)
    }

    func hydrateMediaMessage(_ message: ChatMessage) -> ChatMessage {
        var copy = message
        guard ChatRenderRules.isVoiceMedia(copy.text) else { return copy }
        if copy.kind == .text || copy.kind == .voice {
            copy.kind = .voice
            if !copy.outgoing, copy.audioFile == nil, copy.text.hasPrefix("kode-media:") {
                copy.listened = false
            }
        }
        return copy
    }

    func hydrateStoredMediaMessages() {
        messages = messages.map(hydrateMediaMessage)
    }

    func reactOrEditThread(_ message: ChatMessage, text: String, kind: String) {
        if message.contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == message.contactID }) {
            sendThreadPayload(threadID: message.contactID, mailbox: group.mailbox, key: group.key, retention: group.retention, text: text, replyTo: nil, kind: kind, groupID: group.id, targetID: message.id, storeLocal: false)
        } else if let ids = CallChrome.alanRoomIDs(from: message.contactID), let alan = alanlar.first(where: { $0.id == ids.alanID }) {
            let key = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: ids.roomID)
            let retention = alan.rooms.first(where: { $0.id == ids.roomID })?.retention ?? .hours24
            sendThreadPayload(threadID: message.contactID, mailbox: alanRoomMailbox(alan: alan, roomID: ids.roomID), key: key, retention: retention, text: text, replyTo: nil, kind: kind, alanID: alan.id, roomID: ids.roomID, targetID: message.id, storeLocal: false)
        }
    }

    func sendEncryptedMedia(data: Data, name: String, video: Bool, contact: Contact?, threadID: String?) async {
        guard MediaSendLimits.allows(bytes: data.count, video: video) else {
            toast = video ? "Video en fazla 100 MB olabilir" : "Dosya en fazla 50 MB olabilir"
            return
        }
        let mediaKey = GroupCrypto.freshKey()
        guard let sealed = try? GroupCrypto.seal(data, groupKey: mediaKey) else { return }
        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let ok = await relay.putFeed(id: id, kind: "media", blob: sealed)
        guard ok else {
            toast = "Medya yüklenemedi"
            return
        }
        let card = "kode-media:\(id):\(mediaKey.base64EncodedString()):\(name)"
        if let contact {
            sendText(card, to: contact, replyTo: nil)
        } else if let threadID, threadID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == threadID }) {
            sendGroupText(card, group: group)
        } else if let threadID, let ids = CallChrome.alanRoomIDs(from: threadID), let alan = alanlar.first(where: { $0.id == ids.alanID }), let room = alan.rooms.first(where: { $0.id == ids.roomID }) {
            sendAlanRoomText(card, alan: alan, room: room)
        }
        if ChatRenderRules.isVoiceMedia(card), let threadID = threadID ?? contact?.id,
           let idx = messages.lastIndex(where: { $0.contactID == threadID && $0.outgoing && $0.text == card }) {
            messages[idx].kind = .voice
            messages[idx].audioFile = vault.writeBlob(data, name: "voice-\(messages[idx].id).m4a")
            messages[idx].duration = HapticsAudio.duration(of: data)
            messages[idx].listened = true
            persist()
        } else if ChatRenderRules.isVoiceMedia(card), let threadID = threadID ?? contact?.id,
                  let idx = messages.lastIndex(where: { $0.contactID == threadID && $0.text == card }) {
            messages[idx].kind = .voice
            if messages[idx].audioFile == nil {
                messages[idx].audioFile = vault.writeBlob(data, name: "voice-\(messages[idx].id).m4a")
            }
            if messages[idx].duration <= 0 {
                messages[idx].duration = HapticsAudio.duration(of: data)
            }
            persist()
        }
    }

    func resolveVoiceDuration(_ message: ChatMessage) {
        guard message.duration <= 0 else { return }
        if let file = message.audioFile, let data = vault.readBlob(file) {
            applyVoiceDuration(message.id, data: data)
            return
        }
        guard let card = MediaCard.parse(message.text), ChatRenderRules.isVoiceMedia(message.text) else { return }
        Task {
            guard let data = await loadMedia(card) else { return }
            applyVoiceDuration(message.id, data: data)
        }
    }

    private func applyVoiceDuration(_ id: String, data: Data) {
        guard let idx = messages.firstIndex(where: { $0.id == id }), messages[idx].duration <= 0 else { return }
        let duration = HapticsAudio.duration(of: data)
        guard duration > 0 else { return }
        if messages[idx].audioFile == nil {
            messages[idx].audioFile = vault.writeBlob(data, name: "voice-\(id).m4a")
        }
        messages[idx].kind = .voice
        messages[idx].duration = duration
        persist()
    }

    func editMessage(_ message: ChatMessage, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        guard MessageEditAuth.canEdit(outgoing: message.outgoing, senderID: kodeID, localID: kodeID) || message.outgoing else { return }
        messages[idx].text = trimmed
        messages[idx].payloadJSON = "{\"edited\":true}"
        persist()
        if let contact = contacts.first(where: { $0.id == message.contactID }) {
            if let body = MessageControl.encode(.init(op: "edit", id: message.id, text: trimmed)) {
                transmit(kind: .text, body: body, to: contact, replyTo: nil, messageID: nil)
            }
        } else if message.contactID.hasPrefix("g:") || message.contactID.hasPrefix("a:") {
            reactOrEditThread(message, text: trimmed, kind: "edit")
        }
    }

    func deleteMessageLocal(_ message: ChatMessage) {
        deleteMessage(message)
    }

    func deleteMessageForEveryone(_ message: ChatMessage) {
        guard message.outgoing else { return }
        if let contact = contacts.first(where: { $0.id == message.contactID }) {
            if let body = MessageControl.encode(.init(op: "delete", id: message.id)) {
                transmit(kind: .text, body: body, to: contact, replyTo: nil, messageID: nil)
            }
        } else {
            reactOrEditThread(message, text: message.id, kind: "delete")
        }
        tombstone(message.id, contactID: message.contactID)
    }

    private func applyControl(_ control: MessageControl.Body, contactID: String) {
        switch control.op {
        case "edit":
            guard let text = control.text,
                  let idx = messages.firstIndex(where: { $0.id == control.id && $0.contactID == contactID }) else { return }
            messages[idx].text = text
            messages[idx].payloadJSON = "{\"edited\":true}"
            persist()
        case "delete":
            tombstone(control.id, contactID: contactID)
        default:
            break
        }
    }

    func tombstone(_ id: String, contactID: String) {
        if pinnedMessageIDs[contactID] == id { pinnedMessageIDs.removeValue(forKey: contactID) }
        threadPolls.removeValue(forKey: id)
        guard let idx = messages.firstIndex(where: { $0.id == id && $0.contactID == contactID }) else { return }
        if let file = messages[idx].audioFile { vault.deleteBlob(file) }
        if let file = messages[idx].mediaFile { vault.deleteBlob(file) }
        messages[idx].kind = .text
        messages[idx].text = "Bu mesaj silindi"
        messages[idx].audioFile = nil
        messages[idx].mediaFile = nil
        messages[idx].payloadJSON = "{\"deleted\":true}"
        persist()
    }

    func deleteMessage(_ message: ChatMessage) {
        if let file = message.audioFile { vault.deleteBlob(file) }
        if let file = message.mediaFile { vault.deleteBlob(file) }
        messages.removeAll { $0.id == message.id }
        persist()
    }

    func playRoomVoice(_ message: ChatMessage) {
        if let file = message.audioFile, vault.readBlob(file) != nil {
            playVoice(message)
            return
        }
        guard let card = MediaCard.parse(message.text) else { return }
        Task {
            guard let data = await loadMedia(card), let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
            messages[idx].audioFile = vault.writeBlob(data, name: "voice-\(message.id).m4a")
            messages[idx].kind = .voice
            messages[idx].duration = HapticsAudio.duration(of: data)
            persist()
            playVoice(messages[idx])
        }
    }

    func playVoice(_ message: ChatMessage) {
        cancelTelsizDestruct(message.id)
        if message.audioFile == nil, ChatRenderRules.isVoiceMedia(message.text) || MediaCard.parse(message.text) != nil {
            playRoomVoice(message)
            return
        }
        if playingVoiceID == message.id {
            if voicePlaybackPlaying {
                haptics.pausePlayback()
            } else {
                haptics.resumePlayback()
            }
            return
        }
        guard let file = message.audioFile, let data = vault.readBlob(file) else { return }
        haptics.stopPlayback()
        playingVoiceID = message.id
        voicePlaybackProgress = 0
        haptics.play(data: data, earpiece: settings.proximityEarpiece, rate: voicePlaybackRate)
        if let idx = messages.firstIndex(where: { $0.id == message.id }), messages[idx].duration <= 0 {
            messages[idx].duration = HapticsAudio.duration(of: data)
        }
        markVoiceListened(message)
    }

    func cycleVoicePlaybackRate() {
        switch voicePlaybackRate {
        case 1: voicePlaybackRate = 1.5
        case 1.5: voicePlaybackRate = 2
        default: voicePlaybackRate = 1
        }
        haptics.setPlaybackRate(voicePlaybackRate)
    }

    func seekVoice(_ message: ChatMessage, progress: Double) {
        if playingVoiceID != message.id {
            playVoice(message)
        }
        haptics.seekPlayback(progress: progress)
        voicePlaybackProgress = min(1, max(0, progress))
    }

    private func ingestViewOncePhoto(_ wire: ViewOncePhotoWire, from contact: Contact, messageID: String?) async {
        guard let sealed = await relay.getFeed(id: wire.mediaID),
              let jpeg = try? GroupCrypto.open(sealed, groupKey: wire.key) else {
            toast = "Fotoğraf alınamadı"
            return
        }
        let now = Date()
        let name = vault.writeBlob(jpeg, name: "once-\(UUID().uuidString).jpg")
        let id = messageID ?? UUID().uuidString
        guard !messages.contains(where: { $0.id == id }) else { return }
        messages.append(
            ChatMessage(
                id: id,
                contactID: contact.id,
                kind: .viewOncePhoto,
                text: ViewOncePhoto.bubbleLabel,
                audioFile: nil,
                mediaFile: name,
                outgoing: false,
                createdAt: now,
                expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
                status: .delivered,
                replyTo: nil,
                reaction: nil,
                listened: false,
                collapsed: false,
                payloadJSON: wire.caption.isEmpty ? nil : wire.caption
            )
        )
        persist()
        presentIncoming(from: contact, preview: ViewOncePhoto.bubbleLabel)
    }

    func openViewOnce(_ message: ChatMessage) {
        guard ViewOncePhoto.canOpen(outgoing: message.outgoing, opened: message.viewOnceOpened, hasMedia: message.mediaFile != nil) else { return }
        guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[idx].listened = true
        viewingViewOnceID = message.id
        persist()
        if let contact = contacts.first(where: { $0.id == message.contactID }) {
            transmit(kind: .viewOnceOpened, body: Data(message.id.utf8), to: contact, replyTo: nil, messageID: message.id)
        }
    }

    func consumeViewOnce(_ message: ChatMessage) {
        guard let idx = messages.firstIndex(where: { $0.id == message.id }) else { return }
        markViewOnceDestroyed(at: idx)
        if viewingViewOnceID == message.id { viewingViewOnceID = nil }
    }

    private func markViewOnceDestroyed(at idx: Int) {
        if let file = messages[idx].mediaFile {
            vault.deleteBlob(file)
        }
        messages[idx].mediaFile = nil
        messages[idx].viewOnceOpened = true
        messages[idx].listened = true
        messages[idx].text = ViewOncePhoto.openedLabel
        persist()
    }

    func createInvite() {
        let code = InviteCode.generate()
        invite = InviteTicket(code: code, createdAt: Date(), expiresAt: Date().addingTimeInterval(600))
        if !settings.demoMode {
            let slot = Hex.encode(InviteCode.slotToken(for: code))
            let handshake = identity.publicIdentity
            if let blob = try? PacketPadding.pad((try? JSONEncoder().encode(handshake)) ?? Data()) {
                relay.putInvite(slot: slot, blob: blob)
            }
        }
    }

    func addContactFromInvite(_ raw: String) {
        claimMeetCode(raw)
    }

    func addContactFromQR(_ payload: String) {
        claimMeetCode(payload)
    }

    func claimMeetCode(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.uppercased().hasPrefix("KODE1|") {
            addContactFromIdentityQR(trimmed)
            return
        }
        if let user = Self.username(fromShare: trimmed) {
            Task { await addFriend(username: user) }
            return
        }
        if let user = AccountUsername.normalize(trimmed) {
            Task { await addFriend(username: user) }
            return
        }
        let code = MeetCode.normalize(trimmed)
        guard MeetCode.isWellFormed(code) else {
            toast = "Bağlantı veya KODE ADI geçersiz"
            return
        }
        guard let blob = try? handshakeCard().sealedBlob() else {
            toast = "Davet kartı hazırlanamadı"
            return
        }
        relay.claimHandshake(slot: MeetCode.slotToken(for: code), card: blob) { [weak self] hostBlob in
            guard let self else { return }
            guard let hostBlob, let card = try? HandshakeCard.open(blob: hostBlob) else {
                self.toast = "Buluşma kodu bulunamadı veya süresi doldu"
                return
            }
            self.saveHandshakeContact(card)
            if let contact = self.contacts.first(where: { $0.id == card.kodeID }), contact.friendship != "friends" {
                self.sendFriendRequest(to: contact)
                self.toast = "Arkadaşlık isteği gönderildi"
            } else {
                self.toast = "Kişi eklendi"
            }
        }
    }

    private func addContactFromIdentityQR(_ raw: String) {
        let parts = raw.split(separator: "|").map(String.init)
        guard parts.count >= 4,
              let agreement = Hex.decode(parts[2]),
              let signing = Hex.decode(parts[3]),
              agreement.count == 32,
              signing.count == 32 else {
            toast = "QR kod geçersiz"
            return
        }
        let card = HandshakeCard(
            kodeID: parts[1],
            displayName: parts[1],
            avatarStyle: "anonim",
            agreementPub: agreement,
            signingPub: signing,
            inboxToken: BlindMailbox.inboxTokenHex(agreementPublic: agreement),
            bio: nil,
            presence: nil,
            photoJPEG: nil,
            avatarHidden: false,
            aboutHidden: false
        )
        if card.kodeID == kodeID {
            toast = "Bu sizin kodunuz"
            return
        }
        saveHandshakeContact(card)
        if let contact = contacts.first(where: { $0.id == card.kodeID }), contact.friendship != "friends" {
            sendFriendRequest(to: contact)
            toast = "Arkadaşlık isteği gönderildi"
        } else {
            toast = "Kişi eklendi"
        }
    }

    static func username(fromShare raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if trimmed.contains("://") || trimmed.contains("/"), case .profile(let name) = KodeLink.parse(trimmed) {
            return name
        }
        let prefixes = ["kode://u/", "/l/u/"]
        for prefix in prefixes {
            if let range = lower.range(of: prefix) {
                let name = String(lower[range.upperBound...]).split(separator: "/").first.map(String.init) ?? ""
                return AccountUsername.normalize(name)
            }
        }
        if lower.hasPrefix("@") { return AccountUsername.normalize(String(lower.dropFirst())) }
        return AccountUsername.normalize(trimmed)
    }

    var qrPayload: String {
        "KODE1|\(kodeID)|\(Hex.encode(identity.publicIdentity.agreement))|\(Hex.encode(identity.publicIdentity.signing))"
    }

    func startCall(with contact: Contact) {
        if contact.blocked {
            toast = "Bu kişi engelli"
            return
        }
        if !settings.demoMode && !relayConnected {
            toast = "Çevrimdışısınız. Arama başlatılamadı."
            return
        }
        if !settings.demoMode && contact.displayedPresence == .offline {
            toast = "Kişi çevrimdışı. Arama başlatılamadı."
            return
        }
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                guard granted else {
                    self.micDenied = true
                    self.toast = "KODE şifreli arama için mikrofon izni gerekli"
                    return
                }
                self.beginOutgoingCall(with: contact)
            }
        }
    }

    private func beginOutgoingCall(with contact: Contact) {
        let now = Date()
        let record = CallRecord(
            id: UUID().uuidString,
            contactID: contact.id,
            contactName: contact.displayName,
            outgoing: true,
            missed: false,
            startedAt: now,
            duration: 0,
            relayed: false,
            expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: .twentyFourHours)
        )
        activeCall = record
        callMinimized = false
        markChatRead(record.contactID)
        callPhase = "ringing"
        callRoom = CallFrame.roomToken()
        callKey = CallFrame.freshCallKey()
        relay.setPollWait(200)
        let ringExtra: [String: String] = [
            "room": callRoom,
            "callKey": callKey.base64EncodedString(),
            "callWallpaper": activeCallWallpaper?.rawValue ?? "none",
        ]
        sendCallSignal(type: "ring", callID: record.id, to: contact, extra: ringExtra)
        retryMailboxSignal(type: "ring", callID: record.id, to: contact, extra: ringExtra)
        wakeCalleeVoIP(contact: contact, callID: record.id)
        haptics.playCallTone("tone-ringback", loop: true)
        ringTimeout?.cancel()
        ringTimeout = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            guard let self, !Task.isCancelled, self.callPhase == "ringing", self.activeCall?.id == record.id else { return }
            self.toast = "Yanıt yok"
            self.endCall(localOnly: true, missed: true)
        }
    }

    func answerIncomingCall() {
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                guard granted else {
                    self.micDenied = true
                    self.toast = "KODE şifreli arama için mikrofon izni gerekli"
                    return
                }
                self.finishAnsweringIncomingCall()
            }
        }
    }

    private func finishAnsweringIncomingCall() {
        if let call = incomingCall, call.contactID.hasPrefix("g:") || call.contactID.hasPrefix("a:") {
            answerSharedCall()
            return
        }
        guard var call = incomingCall, let contact = contacts.first(where: { $0.id == call.contactID }) else { return }
        incomingCall = nil
        call.missed = false
        activeCall = call
        callMinimized = false
        markChatRead(call.contactID)
        callPhase = "connecting"
        callConnectedAt = nil
        let answerExtra: [String: String] = [
            "room": callRoom,
            "callKey": callKey.base64EncodedString(),
            "callWallpaper": activeCallWallpaper?.rawValue ?? "none",
        ]
        sendCallSignal(type: "answer", callID: call.id, to: contact, extra: answerExtra)
        retryMailboxSignal(type: "answer", callID: call.id, to: contact, extra: answerExtra)
        relay.setPollWait(200)
        // Stop ringtone before CallAudioController claims .playAndRecord; playing an .ambient
        // tone here triggers an AVAudioSession interruption(.began) right as CallKit activates.
        haptics.stopCallTone()
        haptics.softTick()
        if let uuid = UUID(uuidString: call.id), callsBridge.owns(uuid) {
            callsBridge.answer(uuid: uuid)
        }
        startCallAudio(with: contact)
    }

    func declineIncomingCall() {
        guard let call = incomingCall else { return }
        if call.contactID.hasPrefix("g:") || call.contactID.hasPrefix("a:") {
            haptics.stopCallTone()
            incomingCall = nil
            callPhase = ""
            if !applyingCallKitEnd, let uuid = UUID(uuidString: call.id) { callsBridge.end(uuid: uuid) }
            return
        }
        guard let contact = contacts.first(where: { $0.id == call.contactID }) else { return }
        haptics.stopCallTone()
        haptics.playCallTone("tone-ended", loop: false)
        sendCallSignal(type: "decline", callID: call.id, to: contact)
        if !callRoom.isEmpty, !callKey.isEmpty {
            callRelay.connect(relayURL: Self.liveRelayURL, room: callRoom, secret: callKey)
            callRelay.sendControl("decline")
            callRelay.disconnect()
        }
        var missed = call
        missed.missed = true
        if settings.callLogRule == .twentyFourHours, Self.shouldRecordInCallHistory(contactID: missed.contactID) { calls.insert(missed, at: 0) }
        incomingCall = nil
        callPhase = ""
        if !applyingCallKitEnd, let uuid = UUID(uuidString: call.id) { callsBridge.end(uuid: uuid) }
        persist()
    }

    func endCall() {
        endCall(localOnly: false, missed: false)
    }

    func setCallMuted(_ muted: Bool) {
        callMuted = muted
        callEngine.muted = muted
        webrtc.muted = muted
        sfu.muted = muted
    }

    func setCallDeafened(_ deafened: Bool) {
        callDeafened = deafened
        if deafened { setCallMuted(true) }
        CallAudioController.shared.setDeafened(deafened)
    }

    func setCallSpeaker(_ speaker: Bool) {
        selectCallOutput(speaker ? .speaker : (callHeadsetAvailable ? .headset : .receiver))
    }

    func setCallBluetooth(_ bluetooth: Bool) {
        selectCallOutput(bluetooth ? .headset : .receiver)
    }

    func selectCallOutput(_ output: CallAudioOutput) {
        if output == .headset && !CallAudioController.shared.headsetAvailable {
            toast = "Kulaklık bağlı değil"
            return
        }
        CallAudioController.shared.select(output)
        callAudioOutput = CallAudioController.shared.output
        callSpeaker = callAudioOutput == .speaker
        callBluetooth = callAudioOutput == .headset
    }

    func restoreCallAudio() {
        CallAudioController.shared.ensureAlive()
        webrtc.muted = callMuted
        sfu.muted = callMuted
        callEngine.muted = callMuted
    }

    private var speakingTask: Task<Void, Never>?

    func startSpeakingLoop() {
        speakingTask?.cancel()
        speakingTask = Task { [weak self] in
            while let self, !Task.isCancelled, self.activeCall != nil {
                self.refreshSpeaking()
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
    }

    func refreshSpeaking() {
        var next = Set<String>()
        let localActive = !callMuted && !callEngine.muted && (
            sfu.isSpeaking(localCallIdentity)
            || webrtc.isLocalSpeaking
            || callEngine.isLocalSpeaking
        )
        if localActive {
            next.insert(localCallIdentity)
            next.insert(kodeID)
        }
        if let roster = sfuRoster {
            let anySpecificRemote = roster.participants.contains { $0.identity != localCallIdentity && sfu.isSpeaking($0.identity) }
            for person in roster.participants where person.tracks.contains(where: { $0.kind == "audio" }) {
                if person.identity == localCallIdentity {
                    if localActive { next.insert(person.identity) }
                } else if sfu.isSpeaking(person.identity) || (!anySpecificRemote && sfu.isSpeaking("remote")) {
                    next.insert(person.identity)
                }
            }
        } else if let call = activeCall, !call.contactID.hasPrefix("g:"), !call.contactID.hasPrefix("a:") {
            if webrtc.isRemoteSpeaking || callEngine.isRemoteSpeaking {
                next.insert(call.contactID)
                next.insert("remote")
            }
        }
        if speakingIDs != next { speakingIDs = next }
    }

    static func shouldRecordInCallHistory(contactID: String) -> Bool {
        !contactID.hasPrefix("g:") && !contactID.hasPrefix("a:")
    }

    func noteCallVideoChanged() {
        guard activeCall != nil else { return }
        let shared = activeCall?.contactID.hasPrefix("g:") == true || activeCall?.contactID.hasPrefix("a:") == true
        let screenActive = KODEFeatureFlags.screenSharingEnabled && callScreenOn
        CallAudioController.shared.updateVideo(callCameraOn || screenActive || remoteWebRTCVideo, shared: shared)
        restoreCallAudio()
    }

    func flipCallCamera() {
        callCamera.flip()
    }

    func inviteContactToActiveCall(_ contact: Contact) {
        guard contact.displayedPresence != .offline else {
            toast = "Kişi çevrimdışı"
            return
        }
        if let call = activeCall, call.contactID.hasPrefix("g:"),
           let group = groups.first(where: { "g:\($0.id)" == call.contactID }) {
            inviteToGroup(contact, group: group)
            return
        }
        if let call = activeCall, call.contactID.hasPrefix("a:") {
            toast = "Alan aramasına yalnızca Alan üyeleri katılabilir"
            return
        }
        toast = "Kişi eklemek için grup araması gerekir"
    }

    func toggleCallCamera() {
        if callCameraOn {
            stopCallCamera()
            return
        }
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                guard granted else {
                    self.cameraDenied = true
                    self.toast = "Kamera izni gerekli"
                    return
                }
                if self.usingSFU {
                    if let roster = self.sfuRoster, !roster.cameraSlotsFree, !self.callCameraOn {
                        self.toast = "Aynı anda en fazla 4 kamera açılabilir"
                        return
                    }
                    let ok = await self.sfu.setCameraEnabled(true)
                    if ok {
                        self.callCameraOn = true
                        self.callScreenOn = false
                        self.noteScreenShareSession()
                        self.noteCallVideoChanged()
                    } else {
                        self.toast = "Kamera açılamadı"
                    }
                } else if self.fallbackMachine.usesRelayMedia {
                    do {
                        self.callCamera.onJPEG = { [weak self] jpeg in
                            self?.callRelay.sendVideo(jpeg)
                        }
                        try self.callCamera.start()
                        self.callCameraOn = true
                        self.noteCallVideoChanged()
                    } catch {
                        self.toast = "Kamera başlatılamadı"
                    }
                } else {
                    self.webrtc.setCameraEnabled(true)
                    self.callCameraOn = true
                    self.sendWebRTCSignal(type: "camera", cameraOn: true)
                    self.noteCallVideoChanged()
                }
            }
        }
    }

    func toggleCallScreenShare() {
        guard KODEFeatureFlags.screenSharingEnabled else {
            callScreenOn = false
            remoteScreenShare = false
            return
        }
        if callScreenOn {
            Task { @MainActor in
                if self.usingSFU {
                    _ = await self.sfu.setScreenShareEnabled(false)
                } else {
                    self.webrtc.setScreenShareEnabled(false)
                }
                self.callScreenOn = false
                self.noteScreenShareSession()
                self.webrtcLocalTrack = nil
                if !self.usingSFU {
                    self.sendWebRTCSignal(type: "screen", cameraOn: false)
                }
                self.noteCallVideoChanged()
            }
            return
        }
        Task { @MainActor in
            if self.usingSFU {
                if let roster = self.sfuRoster, !roster.cameraSlotsFree {
                    self.toast = "Aynı anda en fazla 4 kamera açılabilir"
                    return
                }
                self.sfu.onBroadcastStopped = { [weak self] in
                    Task { @MainActor in
                        guard let self, self.callScreenOn else { return }
                        self.toggleCallScreenShare()
                    }
                }
                let ok = await self.sfu.setScreenShareEnabled(true)
                if ok {
                    self.callScreenOn = true
                    self.callCameraOn = false
                    self.webrtcLocalTrack = nil
                    self.noteScreenShareSession()
                    self.noteCallVideoChanged()
                } else {
                    self.toast = "Ekran paylaşımı başlatılamadı"
                }
                return
            }
            self.webrtc.setCameraEnabled(false)
            self.webrtc.onBroadcastStopped = { [weak self] in
                Task { @MainActor in
                    guard let self, self.callScreenOn else { return }
                    self.toggleCallScreenShare()
                }
            }
            self.webrtc.setScreenShareEnabled(true)
            self.callScreenOn = true
            self.callCameraOn = false
            self.webrtcLocalTrack = nil
            self.sendWebRTCSignal(type: "screen", cameraOn: true)
            self.noteScreenShareSession()
            self.noteCallVideoChanged()
        }
    }

    func noteScreenShareSession() {
        if callScreenOn {
            if screenShareStartedAt == nil { screenShareStartedAt = Date() }
            startScreenShareActivity()
            startScreenShareWatch()
        } else {
            screenShareStartedAt = nil
            endScreenShareActivity()
            stopScreenShareWatch()
        }
    }

    private func startScreenShareWatch() {
        screenShareWatch?.invalidate()
        screenShareWatch = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.callScreenOn else { return }
                if ScreenShareIPC.defaults()?.bool(forKey: ScreenShareIPC.defaultsStopKey) == true {
                    self.toggleCallScreenShare()
                }
            }
        }
        guard !screenShareWatching else { return }
        screenShareWatching = true
        let observer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            observer,
            { _, observer, _, _, _ in
                guard let observer else { return }
                let model = Unmanaged<AppModel>.fromOpaque(observer).takeUnretainedValue()
                Task { @MainActor in
                    guard model.callScreenOn else { return }
                    model.toggleCallScreenShare()
                }
            },
            ScreenShareIPC.darwinStop,
            nil,
            .deliverImmediately
        )
    }

    private func stopScreenShareWatch() {
        screenShareWatch?.invalidate()
        screenShareWatch = nil
        if screenShareWatching {
            CFNotificationCenterRemoveObserver(
                CFNotificationCenterGetDarwinNotifyCenter(),
                Unmanaged.passUnretained(self).toOpaque(),
                CFNotificationName(ScreenShareIPC.darwinStop),
                nil
            )
            screenShareWatching = false
        }
    }

    private func startScreenShareActivity() {
        guard ScreenShareSafety.shareContinues(liveActivityStarted: false, appGroupAvailable: ScreenShareIPC.containerURL() != nil) else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = ScreenShareAttributes.ContentState(
            startedAt: screenShareStartedAt ?? Date(),
            peerName: activeCall?.contactName ?? "KODE"
        )
        if let screenShareActivity {
            Task {
                await screenShareActivity.update(ActivityContent(state: state, staleDate: nil))
            }
            return
        }
        let attributes = ScreenShareAttributes(callID: activeCall?.id ?? UUID().uuidString)
        Task { @MainActor in
            do {
                self.screenShareActivity = try Activity.request(
                    attributes: attributes,
                    content: ActivityContent(state: state, staleDate: nil),
                    pushType: nil
                )
            } catch {
                self.screenShareActivity = nil
            }
        }
    }

    private func endScreenShareActivity() {
        let current = screenShareActivity
        screenShareActivity = nil
        Task {
            await current?.end(nil, dismissalPolicy: .immediate)
        }
    }

    func registerVoIPTokenIfNeeded() {
        guard !voipToken.isEmpty else { return }
        Task { await relay.registerVoIP(token: voipToken) }
    }

    func registerAPNsTokenIfNeeded() {
        guard onboarded, !apnsToken.isEmpty else { return }
        let token = apnsToken
        let prefs = currentPushPrefsPayload()
        Task { await relay.registerPushToken(token, prefs: prefs) }
    }

    func syncPushPreferencesIfNeeded() {
        guard onboarded else { return }
        let prefs = currentPushPrefsPayload()
        if !apnsToken.isEmpty {
            let token = apnsToken
            Task { await relay.registerPushToken(token, prefs: prefs) }
        } else {
            Task { await relay.updatePushPrefs(prefs) }
        }
    }

    func handleAppBecameActive() {
        PushNotificationBridge.shared.refreshRegistration()
        refreshAppBadge()
        if onboarded {
            relay.ensureConnected()
            if !apnsToken.isEmpty {
                registerAPNsTokenIfNeeded()
            } else {
                syncPushPreferencesIfNeeded()
            }
        }
    }

    func handlePushNotificationTap(kind: String?) {
        relay.ensureConnected()
        showFeedActivity = false
        incomingBanner = nil
        pendingOpenChatID = nil
        pendingOpenGroupID = nil
        pendingOpenAlanID = nil
        pendingOpenRoomID = nil
        switch kind {
        case PushNotificationKind.story.rawValue, PushNotificationKind.spark.rawValue:
            selectedTab = 1
        case PushNotificationKind.alan.rawValue:
            selectedTab = 2
        case PushNotificationKind.friendRequest.rawValue, PushNotificationKind.friendAccept.rawValue:
            selectedTab = 0
        case PushNotificationKind.dm.rawValue, PushNotificationKind.voice.rawValue,
             PushNotificationKind.nudge.rawValue, PushNotificationKind.group.rawValue,
             PushNotificationKind.mention.rawValue, PushNotificationKind.invite.rawValue:
            selectedTab = 0
        default:
            break
        }
    }

    private func currentPushPrefsPayload() -> [String: Any] {
        let now = Date()
        var blockedSenders: [String] = []
        var mutedSenders: [String: Int64] = [:]
        var nudgeMutedSenders: [String] = []
        for contact in contacts {
            guard let id = relayIdentity(for: contact.signingPub) else { continue }
            if contact.blocked {
                blockedSenders.append(id)
            }
            if let expiry = PushNotificationRules.encodedMuteExpiryMs(until: mutedUntil[contact.id], now: now) {
                mutedSenders[id] = expiry
            }
            if nudgeMutedChatIDs.contains(contact.id) {
                nudgeMutedSenders.append(id)
            }
        }
        var mutedThreads: [String: Int64] = [:]
        for (threadID, until) in mutedUntil where threadID.hasPrefix("g:") || threadID.hasPrefix("a:") {
            if let expiry = PushNotificationRules.encodedMuteExpiryMs(until: until, now: now) {
                mutedThreads[threadID] = expiry
            }
        }
        return [
            "enabled": PresenceRules.shouldNotify(local: profile.presence.kind),
            "quietHours": settings.quietHours,
            "notifyLikes": settings.notifyLikes,
            "notifyMentions": settings.notifyMentions,
            "nudgeEnabled": settings.nudgeEnabled,
            "blockedSenders": blockedSenders,
            "mutedSenders": mutedSenders,
            "nudgeMutedSenders": nudgeMutedSenders,
            "mutedThreads": mutedThreads,
        ]
    }

    private func wakeCalleeVoIP(contact: Contact, callID: String) {
        guard let to = relayIdentity(for: contact.signingPub) else { return }
        Task { await relay.wakeVoIP(to: to, callID: callID) }
    }

    private func reportIncomingCallIfNeeded(callID: String, name: String) {
        if pendingVoIPCallID == callID { return }
        guard UIApplication.shared.applicationState != .active else { return }
        guard let uuid = UUID(uuidString: callID) else { return }
        callsBridge.reportIncoming(uuid: uuid, handle: name)
    }

    private func stopCallCamera(notifyRemote: Bool = true) {
        let wasOn = callCameraOn
        callCamera.stop()
        webrtc.setCameraEnabled(false)
        if usingSFU {
            Task { _ = await sfu.setCameraEnabled(false) }
        }
        callCameraOn = false
        webrtcLocalTrack = nil
        if notifyRemote { noteCallVideoChanged() }
        if wasOn && notifyRemote {
            if fallbackMachine.usesRelayMedia {
                callRelay.sendControl("video_off")
            } else {
                sendWebRTCSignal(type: "camera", cameraOn: false)
            }
        }
    }

    private func endCall(localOnly: Bool, missed: Bool) {
        guard var record = activeCall else { return }
        ringTimeout?.cancel()
        ringTimeout = nil
        if !localOnly, let contact = contacts.first(where: { $0.id == record.contactID }) {
            sendCallSignal(type: "hangup", callID: record.id, to: contact)
            sendWebRTCSignal(type: "hangup")
            callRelay.sendControl("hangup")
        }
        if SharedCallRing.announcesJoin(contactID: record.contactID) {
            announceSharedCallEnd(contactID: record.contactID, callID: record.id)
        }
        haptics.stopCallTone()
        let connectedAt = callConnectedAt
        callConnectedAt = nil
        stopCallAudio()
        haptics.playCallTone("tone-ended", loop: false)
        trackCallDurationIfEligible(record: record, connectedAt: connectedAt)
        record.missed = missed || record.missed
        record.duration = Date().timeIntervalSince(record.startedAt)
        if settings.callLogRule == .twentyFourHours, Self.shouldRecordInCallHistory(contactID: record.contactID) {
            calls.insert(record, at: 0)
        }
        noteMissedCall(record)
        activeCall = nil
        callMinimized = false
        callDeafened = false
        callPhase = ""
        persist()
    }

    func minimizeCallToChat() {
        guard let call = activeCall else { return }
        callMinimized = true
        openChat(forCall: call)
    }

    func restoreCallScreen() {
        guard activeCall != nil, !isAlanHangout else { return }
        callMinimized = false
    }

    func openChat(forCall call: CallRecord) {
        if let groupID = CallChrome.groupID(from: call.contactID) {
            selectedTab = 0
            pendingOpenChatID = nil
            pendingOpenGroupID = groupID
            return
        }
        if let room = CallChrome.alanRoomIDs(from: call.contactID) {
            selectedTab = 2
            pendingOpenAlanID = room.alanID
            pendingOpenRoomID = room.roomID
            return
        }
        if call.contactID.hasPrefix("a:") {
            selectedTab = 2
            pendingOpenAlanID = String(call.contactID.dropFirst(2))
            return
        }
        selectedTab = 0
        pendingOpenGroupID = nil
        pendingOpenChatID = call.contactID
    }

    func markChatUnread(_ threadID: String) {
        chatLastRead[threadID] = .distantPast
        refreshAppBadge()
        persistChatPrefs()
    }

    func markChatRead(_ threadID: String) {
        let unread = messages(for: threadID).filter { !$0.outgoing && $0.status != .read }
        chatLastRead[threadID] = Date()
        refreshAppBadge()
        persistChatPrefs()
        guard PrivacyShare.shouldPublish(localEnabled: settings.readReceipts),
              let contact = contacts.first(where: { $0.id == threadID }) else { return }
        for message in unread {
            if let body = MessageControl.encode(.init(op: "read", id: message.id)) {
                transmit(kind: .receipt, body: body, to: contact, replyTo: nil, messageID: nil)
            }
        }
    }

    func playNextUnplayedVoice(after id: String) {
        guard settings.radioAutoPlay else { return }
        guard let current = messages.first(where: { $0.id == id }) else { return }
        let next = messages(for: current.contactID).first {
            $0.kind == .voice && !$0.outgoing && !$0.listened && $0.createdAt > current.createdAt
        }
        if let next { playVoice(next) }
    }

    func firstUnreadID(in threadID: String) -> String? {
        let last = chatLastRead[threadID]
        return messages(for: threadID).first(where: { !$0.outgoing && (last == nil || $0.createdAt > last!) })?.id
    }

    func unreadCount(for threadID: String) -> Int {
        let stamps = messages(for: threadID).filter { !$0.outgoing }.map(\.createdAt)
        let counted = CallChrome.unreadCount(incomingCreatedAt: stamps, lastRead: chatLastRead[threadID])
        if counted == 0, chatLastRead[threadID] == .distantPast {
            return 1
        }
        return counted
    }

    var activeCallUnreadCount: Int {
        guard let id = activeCall?.contactID else { return 0 }
        return unreadCount(for: id)
    }

    func voiceCount(for threadID: String) -> Int {
        if activeCall?.contactID == threadID {
            return max(1, sfuRoster?.participants.count ?? 1)
        }
        if threadID.hasPrefix("g:") {
            let room = groupCallRoom(String(threadID.dropFirst(2)))
            return rosterSummaries[room]?.0.count ?? 0
        }
        return 0
    }

    var isAlanHangout: Bool {
        activeCall?.contactID.hasPrefix("a:") == true
    }

    var hangoutAlanID: String? {
        guard let contactID = activeCall?.contactID else { return nil }
        return CallChrome.alanRoomIDs(from: contactID)?.alanID
    }

    var hangoutRoomID: String? {
        guard let contactID = activeCall?.contactID else { return nil }
        return CallChrome.alanRoomIDs(from: contactID)?.roomID
    }

    var showsAlanHangoutBar: Bool {
        showsMiniMasaBar
    }

    var showsExpandedAlanMasa: Bool {
        selectedTab == 2 && alanMasaPresentation == .buyuk && (isAlanHangout || previewAlanMasaID != nil)
    }

    var showsMiniMasaBar: Bool {
        guard isAlanHangout else { return false }
        if showsExpandedAlanMasa { return false }
        return alanMasaPresentation == .kucuk || selectedTab != 2
    }

    var showsOrtaAlanMasa: Bool {
        isAlanHangout && selectedTab == 2 && alanMasaPresentation == .orta
    }

    func masaRoom(for alan: KodeAlan) -> KodeAlanRoom? {
        alan.rooms.first(where: \.isVoice) ?? alan.rooms.first
    }

    func orderedAlanlar() -> [KodeAlan] {
        let pinned = pinnedAlanIDs.compactMap { id in alanlar.first(where: { $0.id == id }) }
        let rest = alanlar.filter { alan in !pinnedAlanIDs.contains(alan.id) }
        return pinned + rest
    }

    func isAlanPinned(_ alanID: String) -> Bool {
        pinnedAlanIDs.contains(alanID)
    }

    func pinAlanToFront(_ alanID: String) {
        var next = pinnedAlanIDs.filter { $0 != alanID }
        next.insert(alanID, at: 0)
        pinnedAlanIDs = next
        UserDefaults.standard.set(next, forKey: "kode.pinnedAlanIDs")
    }

    func unpinAlan(_ alanID: String) {
        pinnedAlanIDs.removeAll { $0 == alanID }
        UserDefaults.standard.set(pinnedAlanIDs, forKey: "kode.pinnedAlanIDs")
    }

    func isSeatedAtMasa(alanID: String) -> Bool {
        hangoutAlanID == alanID
    }

    func sitAtMasa(alan: KodeAlan, seat: Int? = nil) {
        guard let room = masaRoom(for: alan) else {
            toast = "Masaya oturmak için bir oda gerekli"
            return
        }
        if let seat, (0...7).contains(seat) {
            masaPreferredSeat = seat
        } else if masaPreferredSeat == nil {
            masaPreferredSeat = firstOpenMasaSeat(identities: masaPreviewIdentities(for: alan))
        }
        let keepExpanded = alanMasaPresentation == .buyuk || previewAlanMasaID == alan.id
        startAlanRoomCall(alan: alan, room: room)
        alanMasaPresentation = keepExpanded ? .buyuk : .orta
        previewAlanMasaID = nil
        selectedTab = 2
        pendingOpenAlanID = alan.id
        if !callSpeaker { setCallSpeaker(true) }
    }

    func minimizeAlanMasa() {
        if isAlanHangout {
            alanMasaPresentation = .kucuk
        } else {
            previewAlanMasaID = nil
            alanMasaPresentation = .orta
        }
    }

    func expandAlanMasa(alan: KodeAlan? = nil) {
        selectedTab = 2
        if isAlanHangout {
            if let alanID = hangoutAlanID { pendingOpenAlanID = alanID }
            previewAlanMasaID = nil
        } else if let alanID = alan?.id ?? previewAlanMasaID ?? viewingAlanID {
            previewAlanMasaID = alanID
            pendingOpenAlanID = alanID
        } else {
            return
        }
        alanMasaPresentation = .buyuk
    }

    func restoreAlanMasaOrta() {
        selectedTab = 2
        if isAlanHangout {
            if let alanID = hangoutAlanID { pendingOpenAlanID = alanID }
            alanMasaPresentation = .orta
        } else {
            previewAlanMasaID = nil
            alanMasaPresentation = .orta
        }
    }

    func moveMasaSeat(to seat: Int) {
        guard isAlanHangout, (0...7).contains(seat) else { return }
        let identities = currentMasaIdentities()
        let occupied = masaSeatAssignments(identities: identities).filter { index, identity in
            index != masaPreferredSeat && !isLocalMasaIdentity(identity)
        }
        guard occupied[seat] == nil else { return }
        masaPreferredSeat = seat
        KODEHaptics.light()
    }

    func tapMasaSeat(_ seat: Int, alan: KodeAlan) {
        guard (0...7).contains(seat) else { return }
        if isSeatedAtMasa(alanID: alan.id) {
            if masaPreferredSeat == seat { return }
            moveMasaSeat(to: seat)
        } else {
            KODEHaptics.light()
            sitAtMasa(alan: alan, seat: seat)
        }
    }

    func masaPreviewIdentities(for alan: KodeAlan) -> [String] {
        if isSeatedAtMasa(alanID: alan.id) {
            return currentMasaIdentities()
        }
        guard let room = masaRoom(for: alan) else { return [] }
        return rosterSummaries[room.id]?.0.identities ?? demoRoomOccupancy[room.id]?.identities ?? []
    }

    func currentMasaIdentities() -> [String] {
        if let roster = sfuRoster?.participants.map(\.identity), !roster.isEmpty {
            return Array(roster.prefix(KodeLimits.voiceParticipantsMax))
        }
        return [localCallIdentity]
    }

    func masaSeatAssignments(identities: [String]) -> [Int: String] {
        var assigned: [Int: String] = [:]
        var remaining = identities
        if let local = remaining.first(where: isLocalMasaIdentity),
           let preferred = masaPreferredSeat,
           (0...7).contains(preferred) {
            assigned[preferred] = local
            remaining.removeAll { $0 == local }
        }
        remaining.sort()
        var seat = 0
        for identity in remaining {
            while assigned[seat] != nil { seat += 1 }
            guard seat <= 7 else { break }
            assigned[seat] = identity
            seat += 1
        }
        return assigned
    }

    func firstOpenMasaSeat(identities: [String]) -> Int {
        let taken = Set(masaSeatAssignments(identities: identities).keys)
        return (0...7).first(where: { !taken.contains($0) }) ?? 0
    }

    func isLocalMasaIdentity(_ identity: String) -> Bool {
        identity == localCallIdentity || identity == kodeID
    }

    func toggleMasaSpeaker() {
        if callDeafened {
            setCallDeafened(false)
            setCallSpeaker(true)
        } else {
            setCallDeafened(true)
        }
    }

    func masaSeatDurationLabel(for identity: String, now: Date = Date()) -> String {
        let started = masaSeatJoinedAt[identity] ?? activeCall?.startedAt ?? now
        let minutes = max(0, Int(now.timeIntervalSince(started) / 60))
        if minutes < 60 { return "\(max(minutes, 1)) dk" }
        let hours = minutes / 60
        let remain = minutes % 60
        return remain == 0 ? "\(hours) sa" : "\(hours) sa \(remain) dk"
    }

    func noteMasaRoster(_ snapshot: SFURosterSnapshot?) {
        guard isAlanHangout, let snapshot else {
            if !isAlanHangout { masaSeatJoinedAt = [:] }
            return
        }
        let live = Set(snapshot.participants.map(\.identity))
        var next = masaSeatJoinedAt.filter { live.contains($0.key) }
        let now = Date()
        for identity in live where next[identity] == nil {
            if identity == localCallIdentity || identity == kodeID, let started = activeCall?.startedAt {
                next[identity] = started
            } else {
                next[identity] = now
            }
        }
        masaSeatJoinedAt = next
        refreshMasaVideoMap()
    }

    func refreshMasaVideoMap() {
        var map = sfu.remoteVideoTracksByIdentity()
        if map.isEmpty, let roster = sfuRoster {
            let cameraPeople = roster.participants.filter {
                $0.cameraOn && $0.identity != localCallIdentity && $0.identity != kodeID
            }
            for (index, person) in cameraPeople.enumerated() where index < groupRemoteVideoTracks.count {
                map[person.identity] = groupRemoteVideoTracks[index]
            }
        }
        groupRemoteVideoByIdentity = map
    }

    func groupCallRoom(_ groupID: String) -> String {
        String(SHA256.hash(data: Data("group-\(groupID)".utf8)).map { String(format: "%02x", $0) }.joined().prefix(32))
    }

    func refreshGroupVoice(_ group: KodeGroup) async {
        let room = groupCallRoom(group.id)
        guard let summary = await SFUClient.summary(room: room) else { return }
        rosterSummaries[room] = (summary, Date())
    }

    func calls(for threadID: String) -> [CallRecord] {
        calls.filter { $0.contactID == threadID }
    }

    func callTimelineMessages(for threadID: String) -> [ChatMessage] {
        calls(for: threadID).map { call in
            ChatMessage(
                id: "call-\(call.id)",
                contactID: call.contactID,
                kind: .system,
                text: CallTimelineCopy.line(missed: call.missed, outgoing: call.outgoing, duration: call.duration),
                audioFile: nil,
                mediaFile: nil,
                outgoing: call.outgoing,
                createdAt: call.startedAt,
                expiresAt: call.expiresAt,
                status: .delivered,
                replyTo: nil,
                reaction: nil,
                listened: true,
                collapsed: false,
                payloadJSON: "{\"card\":\"call\",\"callID\":\"\(call.id)\"}"
            )
        }
    }

    func callRecord(forTimelineMessage message: ChatMessage) -> CallRecord? {
        guard message.payloadJSON?.contains("\"card\":\"call\"") == true else { return nil }
        let id = message.id.hasPrefix("call-") ? String(message.id.dropFirst(5)) : message.id
        return calls.first(where: { $0.id == id })
    }

    func callBack(_ call: CallRecord) {
        if call.contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == call.contactID }) {
            startGroupCall(group)
            return
        }
        if let ids = CallChrome.alanRoomIDs(from: call.contactID),
           let alan = alanlar.first(where: { $0.id == ids.alanID }),
           let room = alan.rooms.first(where: { $0.id == ids.roomID }) {
            startAlanRoomCall(alan: alan, room: room)
            return
        }
        if let contact = contacts.first(where: { $0.id == call.contactID }) {
            startCall(with: contact)
        }
    }

    func noteMissedCall(_ record: CallRecord) {
        guard record.missed else { return }
        feedActivity.insert(FeedActivityItem(
            id: "missed-\(record.id)",
            postID: record.contactID,
            kind: "missed",
            actorID: record.contactID,
            actorName: record.contactName,
            text: "Cevapsız arama",
            createdAt: record.startedAt,
            read: false
        ), at: 0)
    }

    var minimizedCallElapsed: TimeInterval {
        guard callPhase == "active", let started = callConnectedAt else { return 0 }
        return Date().timeIntervalSince(started)
    }

    var minimizedCallBarText: String {
        CallChrome.minimizedBarText(
            phase: callPhase,
            connectedElapsed: callPhase == "active" ? minimizedCallElapsed : nil
        )
    }

    private func sendCallSignal(type: String, callID: String, to contact: Contact, extra: [String: String] = [:]) {
        var body: [String: String] = ["type": type, "callId": callID]
        extra.forEach { body[$0.key] = $0.value }
        let data = (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
        transmit(kind: .callSignal, body: data, to: contact, replyTo: nil, messageID: nil)
    }

    private func startCallAudio(with contact: Contact) {
        ringTimeout?.cancel()
        ringTimeout = nil
        if callKey.count != 32,
           let secret = try? PairwiseSession.sharedSecret(
            myAgreementPrivate: identity.identity.agreementPrivate,
            theirAgreementPublic: contact.agreementPub
           ) {
            callKey = CallFrame.deriveKey(secret: secret, room: callRoom).withUnsafeBytes { Data($0) }
        }
        callSecret = callKey
        callContactID = contact.id
        callMuted = false
        callSpeaker = false
        callBluetooth = KODEAudioSession.externalRouteActive()
        beginCallAudio(callID: activeCall?.id ?? UUID().uuidString, handle: contact.shownName, outgoing: activeCall?.outgoing == true)
        callEngine.muted = false
        relay.setPollWait(200)
        callRelay.onFrame = { [weak self] pcm in
            Task { @MainActor in
                self?.callEngine.play(pcm)
            }
        }
        callRelay.onVideo = { [weak self] jpeg in
            Task { @MainActor in
                self?.remoteCallJPEG = jpeg
            }
        }
        guard !callRoom.isEmpty, callKey.count == 32 else {
            toast = "Arama odası kurulamadı"
            return
        }
        callRelay.onControl = { [weak self] kind in
            Task { @MainActor in
                guard let self else { return }
                if kind == "decline" || kind == "hangup" {
                    self.endCall(localOnly: true, missed: kind == "decline")
                } else if kind == "video_off" {
                    self.remoteCallJPEG = nil
                }
            }
        }
        callRelay.onSignal = { [weak self] blob in
            Task { @MainActor in
                self?.handleCallSignalBlob(blob, contact: contact)
            }
        }
        callRelay.connect(relayURL: Self.liveRelayURL, room: callRoom, secret: callKey)
        startSpeakingLoop()
        startPreferredCallTransport(with: contact)
    }

    private func startPreferredCallTransport(with contact: Contact) {
        Task { @MainActor in
            let status = await SFUClient.status()
            let mediaKey = CallMediaKey.derive(callKey: self.callKey, room: self.callRoom, epoch: self.mediaEpoch)
            let choice = CallTransportPolicy.choose(
                sfuAvailable: status.available,
                frameE2EEReady: mediaKey.count == 32,
                preferSFU: true
            )
            if choice == .sfu {
                await self.startSFU(mediaKey: mediaKey)
            } else {
                self.startWebRTC(with: contact)
            }
        }
    }

    func startSFU(mediaKey: Data) async {
        usingSFU = true
        callPathStatus = ""
        let ice = await relay.fetchTurnCredentials()
        let identityHex = SHA256.hash(data: identity.publicIdentity.signing).map { String(format: "%02x", $0) }.joined()
        sfu.muted = callMuted
        sfu.onConnected = { [weak self] in
            Task { @MainActor in
                self?.markCallMediaConnected()
            }
        }
        sfu.onFailed = { [weak self] in
            Task { @MainActor in
                guard let self, self.usingSFU else { return }
                self.usingSFU = false
                self.sfu.stop()
                if let contact = self.contacts.first(where: { $0.id == self.callContactID }) {
                    self.startWebRTC(with: contact)
                } else {
                    self.toast = "Grup araması bağlanamadı"
                    self.callPhase = "failed"
                }
            }
        }
        sfu.onRemoteVideo = { [weak self] track in
            Task { @MainActor in
                self?.webrtcRemoteTrack = track
                self?.remoteWebRTCVideo = track != nil
                self?.noteCallVideoChanged()
            }
        }
        sfu.onRemoteVideos = { [weak self] tracks in
            Task { @MainActor in
                self?.groupRemoteVideoTracks = tracks
                self?.refreshMasaVideoMap()
            }
        }
        sfu.onRemoteVideosByIdentity = { [weak self] map in
            Task { @MainActor in
                guard let self else { return }
                if map.isEmpty {
                    self.refreshMasaVideoMap()
                } else {
                    self.groupRemoteVideoByIdentity = map
                }
            }
        }
        sfu.onLocalVideo = { [weak self] track in
            Task { @MainActor in
                self?.webrtcLocalTrack = track
            }
        }
        sfu.onRoster = { [weak self] snapshot in
            Task { @MainActor in
                guard let self else { return }
                let previous = self.sfuRoster?.participants.count ?? 0
                self.sfuRoster = snapshot
                self.noteMasaRoster(snapshot)
                let remoteSharing = KODEFeatureFlags.screenSharingEnabled && snapshot.participants.contains {
                    $0.screenShare && $0.identity != self.localCallIdentity && $0.identity != self.kodeID
                }
                self.remoteScreenShare = remoteSharing
                let liveVideo = Set(snapshot.participants.filter { $0.cameraOn || $0.screenShare }.map(\.sessionId))
                if liveVideo.isEmpty {
                    self.groupRemoteVideoTracks = []
                    self.remoteWebRTCVideo = false
                    self.webrtcRemoteTrack = nil
                    self.remoteCallJPEG = nil
                    self.remoteScreenShare = false
                }
                if SFUPullPlan.shouldRotateMediaKey(
                    contactID: self.callContactID ?? "",
                    previousCount: previous,
                    currentCount: snapshot.participants.count
                ) {
                    self.rotateCallMediaKey()
                }
                self.refreshSpeaking()
            }
        }
        do {
            try await sfu.start(room: callRoom, identity: identityHex, mediaKey: mediaKey, iceServers: ice)
            sfu.applyRoute(speaker: callSpeaker, bluetooth: callBluetooth)
            restoreCallAudio()
            if !sfu.e2eeReady {
                throw NSError(domain: "KODECall", code: 30, userInfo: [NSLocalizedDescriptionKey: "E2EE yok"])
            }
        } catch {
            usingSFU = false
            sfu.stop()
            if let contact = contacts.first(where: { $0.id == callContactID }) {
                startWebRTC(with: contact)
            } else {
                toast = "Grup araması bağlanamadı"
                callPhase = "failed"
            }
        }
    }

    func presentSharedCall(contactID: String, title: String, callID: String) {
        guard SharedCallRing.shouldPresent(
            event: .ring,
            callID: callID,
            seen: seenSharedCallIDs,
            alreadyInCall: activeCall != nil,
            alreadyRinging: incomingCall != nil,
            contactID: contactID
        ) else { return }
        seenSharedCallIDs.insert(callID)
        incomingCall = CallRecord(
            id: callID,
            contactID: contactID,
            contactName: title,
            outgoing: false,
            missed: false,
            startedAt: Date(),
            duration: 0,
            relayed: false,
            expiresAt: AutoDestructEngine.expiry(createdAt: Date(), interval: .twentyFourHours)
        )
        callPhase = "incoming"
        if PresenceRules.shouldRingIncomingCall(local: profile.presence.kind) {
            haptics.playCallTone("kode-ringtone", loop: true)
            haptics.nudgeBurst()
        }
        reportIncomingCallIfNeeded(callID: callID, name: title)
    }

    func endSharedCallRing(callID: String) {
        guard SharedCallRing.shouldStopRinging(event: .end, callID: callID, ringingCallID: incomingCall?.id) else { return }
        haptics.stopCallTone()
        incomingCall = nil
        if callPhase == "incoming" { callPhase = "" }
    }

    func answerSharedCall() {
        guard let call = incomingCall else { return }
        haptics.stopCallTone()
        incomingCall = nil
        if call.contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == call.contactID }) {
            startGroupCall(group, announce: false, callID: call.id)
        } else if let ids = CallChrome.alanRoomIDs(from: call.contactID),
                  let alan = alanlar.first(where: { $0.id == ids.alanID }),
                  let room = alan.rooms.first(where: { $0.id == ids.roomID }) {
            startAlanRoomCall(alan: alan, room: room, announce: false, callID: call.id)
        }
    }

    private func rotateCallMediaKey() {
        guard callKey.count == 32, !callRoom.isEmpty else { return }
        let rotated = CallMediaKey.rotate(callKey: callKey, room: callRoom, epoch: mediaEpoch)
        mediaEpoch = rotated.epoch
        sfu.rotateMediaKey(rotated.key, epoch: mediaEpoch)
        restoreCallAudio()
        if let contact = contacts.first(where: { $0.id == callContactID }), let callID = activeCall?.id {
            sendCallSignal(type: "media-key", callID: callID, to: contact, extra: [
                "epoch": String(mediaEpoch),
                "room": callRoom,
            ])
        }
    }

    private func retryMailboxSignal(type: String, callID: String, to contact: Contact, extra: [String: String]) {
        mailboxSignalRetry?.cancel()
        mailboxSignalRetry = Task { @MainActor [weak self] in
            for delay in CallSignalDelivery.mailboxRetryDelaysMs {
                try? await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000)
                guard let self, !Task.isCancelled else { return }
                if type == "ring", self.callPhase != "ringing" { return }
                if type == "answer", self.activeCall?.id != callID { return }
                self.sendCallSignal(type: type, callID: callID, to: contact, extra: extra)
            }
        }
    }

    private func startWebRTC(with contact: Contact) {
        fallbackTimer?.cancel()
        sdpRetransmitTask?.cancel()
        fallbackMachine = CallFallbackMachine()
        fallbackMachine.start(nowMs: Int64(Date().timeIntervalSince1970 * 1000))
        callSession.begin(
            role: activeCall?.outgoing == true ? .caller : .callee,
            callId: activeCall?.id ?? "",
            nowMs: Int64(Date().timeIntervalSince1970 * 1000)
        )
        if activeCall?.outgoing == true { callSession.markAnsweredByCaller() }
        callPathStatus = fallbackMachine.statusTR
        relayMediaStarted = false
        signalSeq = 0
        webrtcReady = false
        pendingCallSignalBlobs.removeAll()
        webrtc.muted = callMuted
        webrtc.onLocalSDP = { [weak self] sdp in
            Task { @MainActor in
                guard let self else { return }
                let resolved: String
                if sdp.type == .offer {
                    resolved = self.signalSeq == 0 ? "offer" : "renegotiate"
                } else {
                    resolved = self.fallbackMachine.phase == .p2p || self.callCameraOn ? "renegotiate-answer" : "answer"
                }
                self.sendWebRTCSignal(
                    type: resolved,
                    sdp: sdp.sdp,
                    sdpType: sdp.type == .offer ? "offer" : "answer",
                    fingerprint: CallSignaling.extractFingerprint(from: sdp.sdp)
                )
                self.startSDPRetransmit()
            }
        }
        webrtc.onIceCandidate = { [weak self] candidate in
            Task { @MainActor in
                self?.sendWebRTCSignal(
                    type: "ice",
                    candidate: candidate.sdp,
                    sdpMid: candidate.sdpMid,
                    sdpMLineIndex: candidate.sdpMLineIndex,
                    fingerprint: self?.webrtc.localFingerprint
                )
            }
        }
        webrtc.onConnected = { [weak self] in
            Task { @MainActor in
                guard let self, self.fallbackMachine.phase == .connecting || self.fallbackMachine.phase == .p2p else { return }
                self.fallbackMachine.iceConnected()
                self.callSession.iceConnected()
                self.callPathStatus = self.fallbackMachine.statusTR
                self.fallbackTimer?.cancel()
                self.sdpRetransmitTask?.cancel()
                self.markCallMediaConnected()
            }
        }
        webrtc.onFailed = { [weak self] in
            Task { @MainActor in
                self?.enterRelayFallback(notifyPeer: true)
            }
        }
        webrtc.onRemoteVideo = { [weak self] track in
            Task { @MainActor in
                self?.webrtcRemoteTrack = track
                self?.remoteWebRTCVideo = track != nil
                if track == nil { self?.remoteCallJPEG = nil }
                self?.noteCallVideoChanged()
            }
        }
        webrtc.onLocalVideo = { [weak self] track in
            Task { @MainActor in
                self?.webrtcLocalTrack = track
            }
        }
        webrtc.onRemoteDescriptionApplied = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let flushed = self.callSession.markRemoteDescriptionSet()
                self.applyCallDecisions(flushed.map { .apply($0) }, contact: contact)
            }
        }
        Task { @MainActor in
            let ice = await self.relay.fetchTurnCredentials()
            do {
                try self.webrtc.start(polite: self.activeCall?.outgoing != true, preferSpeaker: self.callSpeaker, iceServers: ice)
                self.webrtc.applyRoute(speaker: self.callSpeaker, bluetooth: self.callBluetooth)
                self.restoreCallAudio()
                self.webrtcReady = true
                let ready = self.callSession.markLocalReady()
                self.applyCallDecisions(ready.map { .apply($0) }, contact: contact)
                self.flushPendingCallSignals(contact: contact)
                if self.activeCall?.outgoing == true {
                    self.webrtc.createOffer()
                }
                self.fallbackTimer?.cancel()
                self.fallbackTimer = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(CallSignaling.iceTimeoutMs) * 1_000_000)
                    guard let self, !Task.isCancelled else { return }
                    if self.fallbackMachine.tick(nowMs: Int64(Date().timeIntervalSince1970 * 1000)) {
                        self.callSession.tick(nowMs: Int64(Date().timeIntervalSince1970 * 1000))
                        self.enterRelayFallback(notifyPeer: true)
                    }
                }
            } catch {
                self.enterRelayFallback(notifyPeer: true)
            }
        }
        _ = contact
    }

    var activeRemoteVideoTrack: RTCVideoTrack? { webrtcRemoteTrack }
    var activeLocalVideoTrack: RTCVideoTrack? { webrtcLocalTrack }

    private func handleCallSignalBlob(_ blob: Data, contact: Contact) {
        if !webrtcReady {
            pendingCallSignalBlobs.append(blob)
            return
        }
        let key = CallFrame.sharedKey(callKey)
        guard let message = CallSignaling.open(blob, key: key),
              CallSignaling.verify(message, publicKey: contact.signingPub),
              message.callId == (activeCall?.id ?? incomingCall?.id) else { return }
        applyCallDecisions([callSession.ingest(message)], contact: contact)
    }

    private func flushPendingCallSignals(contact: Contact) {
        let queued = pendingCallSignalBlobs
        pendingCallSignalBlobs.removeAll()
        for blob in queued {
            handleCallSignalBlob(blob, contact: contact)
        }
    }

    private func applyCallDecisions(_ decisions: [CallSignalDecision], contact: Contact) {
        for decision in decisions {
            guard case .apply(let message) = decision else { continue }
            switch message.type {
            case "offer", "renegotiate":
                guard let sdp = message.sdp, let fingerprint = message.fingerprint else { continue }
                webrtc.applyRemote(sdp: RTCSessionDescription(type: .offer, sdp: sdp), expectedFingerprint: fingerprint)
            case "answer", "renegotiate-answer":
                guard let sdp = message.sdp, let fingerprint = message.fingerprint else { continue }
                webrtc.applyRemote(sdp: RTCSessionDescription(type: .answer, sdp: sdp), expectedFingerprint: fingerprint)
            case "ice":
                guard let candidate = message.candidate else { continue }
                webrtc.addIce(RTCIceCandidate(sdp: candidate, sdpMLineIndex: message.sdpMLineIndex ?? 0, sdpMid: message.sdpMid))
            case "camera":
                if message.cameraOn != true {
                    remoteWebRTCVideo = false
                    webrtcRemoteTrack = nil
                    remoteScreenShare = false
                }
            case "screen":
                remoteScreenShare = KODEFeatureFlags.screenSharingEnabled && (message.cameraOn == true)
                if message.cameraOn != true {
                    remoteWebRTCVideo = false
                }
            case "fallback":
                callSession.peerRequestedFallback()
                enterRelayFallback(notifyPeer: false)
            case "hangup":
                endCall(localOnly: true, missed: callPhase != "active")
            default:
                break
            }
        }
        _ = contact
    }

    private func startSDPRetransmit() {
        sdpRetransmitTask?.cancel()
        sdpRetransmitTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.callSession.shouldRetransmitSDP {
                try? await Task.sleep(nanoseconds: UInt64(CallSignalDelivery.retransmitIntervalMs) * 1_000_000)
                guard !Task.isCancelled, self.callSession.shouldRetransmitSDP, let last = self.callSession.lastLocalSDP else { return }
                self.callRelay.sendSignal(
                    (try? CallSignaling.seal(last, key: CallFrame.sharedKey(self.callKey), sequence: last.seq)) ?? Data()
                )
            }
        }
    }

    func markCallMediaConnected() {
        if callPhase != "active" {
            callPhase = "active"
        }
        if callConnectedAt == nil {
            callConnectedAt = Date()
            haptics.stopCallTone()
            let shared = activeCall?.contactID.hasPrefix("g:") == true || activeCall?.contactID.hasPrefix("a:") == true
            if let call = activeCall, call.outgoing, !shared, let uuid = UUID(uuidString: call.id) {
                callsBridge.reportOutgoingConnected(uuid: uuid)
            }
            if (shared || settings.preferSpeaker),
               !CallAudioController.shared.userChoseOutput,
               CallAudioController.shared.output != .headset {
                selectCallOutput(.speaker)
            }
            if settings.cameraDefaultOn, !callCameraOn { toggleCallCamera() }
        }
        startSpeakingLoop()
        mailboxSignalRetry?.cancel()
        // Media is up: re-assert the call session and WebRTC audio in case
        // activation or an interruption left the audio unit disabled.
        restoreCallAudio()
    }

    private func sendWebRTCSignal(
        type: String,
        sdp: String? = nil,
        sdpType: String? = nil,
        candidate: String? = nil,
        sdpMid: String? = nil,
        sdpMLineIndex: Int32? = nil,
        fingerprint: String? = nil,
        cameraOn: Bool? = nil
    ) {
        guard let callID = activeCall?.id ?? incomingCall?.id, callKey.count == 32 else { return }
        signalSeq &+= 1
        let message = CallSignalMessage(
            callId: callID,
            type: type,
            sdp: sdp,
            sdpType: sdpType,
            candidate: candidate,
            sdpMid: sdpMid,
            sdpMLineIndex: sdpMLineIndex,
            fingerprint: fingerprint ?? (webrtc.localFingerprint.isEmpty ? nil : webrtc.localFingerprint),
            cameraOn: cameraOn,
            seq: signalSeq
        )
        guard let signed = try? CallSignaling.sign(message, privateKey: identity.identity.signingPrivate),
              let sealed = try? CallSignaling.seal(signed, key: CallFrame.sharedKey(callKey), sequence: signalSeq) else { return }
        if type == "offer" || type == "answer" || type == "renegotiate" || type == "renegotiate-answer" {
            callSession.rememberLocalSDP(signed)
        }
        callRelay.sendSignal(sealed)
    }

    private func enterRelayFallback(notifyPeer: Bool) {
        guard fallbackMachine.phase == .connecting || fallbackMachine.phase == .p2p else { return }
        fallbackMachine.iceFailed()
        callSession.iceFailed()
        callPathStatus = fallbackMachine.statusTR
        fallbackTimer?.cancel()
        sdpRetransmitTask?.cancel()
        markCallMediaConnected()
        if notifyPeer { sendWebRTCSignal(type: "fallback") }
        webrtc.stop()
        webrtcRemoteTrack = nil
        webrtcLocalTrack = nil
        remoteWebRTCVideo = false
        restoreCallAudio()
        startRelayMedia()
        if var record = activeCall {
            record.relayed = true
            activeCall = record
        }
    }

    func startRelayMedia() {
        guard !relayMediaStarted else { return }
        relayMediaStarted = true
        callEngine.onCaptured = { [weak self] pcm in
            self?.callRelay.send(pcm: pcm)
        }
        do {
            try callEngine.start(preferSpeaker: callSpeaker)
            callEngine.applyRoute(speaker: callSpeaker, bluetooth: callBluetooth)
            restoreCallAudio()
        } catch {
            toast = "Arama sesi başlatılamadı"
        }
        if callCameraOn {
            callCamera.onJPEG = { [weak self] jpeg in
                self?.callRelay.sendVideo(jpeg)
            }
            try? callCamera.start()
        }
    }

    private func stopCallAudio() {
        fallbackTimer?.cancel()
        fallbackTimer = nil
        sdpRetransmitTask?.cancel()
        sdpRetransmitTask = nil
        mailboxSignalRetry?.cancel()
        mailboxSignalRetry = nil
        fallbackMachine.hangup()
        callSession.hangup()
        webrtcReady = false
        pendingCallSignalBlobs.removeAll()
        callPathStatus = ""
        webrtc.stop()
        sfu.stop()
        usingSFU = false
        if usingFrameVoice, !frameVoiceSession.isEmpty, !callRoom.isEmpty {
            let leavingRoom = callRoom
            let leavingSession = frameVoiceSession
            Task { await SFUClient.leave(room: leavingRoom, sessionId: leavingSession) }
        }
        usingFrameVoice = false
        frameVoiceSession = ""
        frameVoiceRosterTask?.cancel()
        frameVoiceRosterTask = nil
        callScreenOn = false
        noteScreenShareSession()
        remoteScreenShare = false
        mediaEpoch = 1
        sfuRoster = nil
        groupRemoteVideoTracks = []
        groupRemoteVideoByIdentity = [:]
        masaSeatJoinedAt = [:]
        masaPreferredSeat = nil
        previewAlanMasaID = nil
        alanMasaPresentation = .orta
        webrtcRemoteTrack = nil
        webrtcLocalTrack = nil
        remoteWebRTCVideo = false
        relayMediaStarted = false
        callRelay.disconnect()
        callEngine.stop()
        stopCallCamera(notifyRemote: false)
        remoteCallJPEG = nil
        speakingTask?.cancel()
        speakingTask = nil
        speakingIDs = []
        callSecret.removeAll()
        callKey.removeAll()
        callContactID = nil
        callRoom = ""
        callMuted = false
        callAudioOutput = .receiver
        CallAudioController.shared.endCall()
        if !applyingCallKitEnd, let id = activeCall?.id, let uuid = UUID(uuidString: id) {
            callsBridge.end(uuid: uuid)
        }
        relay.setPollWait(5_000)
    }

    func beginCallAudio(callID: String, handle: String, outgoing: Bool) {
        let shared = activeCall?.contactID.hasPrefix("g:") == true || activeCall?.contactID.hasPrefix("a:") == true
        let uuid = UUID(uuidString: callID)
        // Group and Alan voice stay in-app. CallKit activation is only for 1:1 calls.
        if !shared, outgoing, let uuid {
            callsBridge.startOutgoing(uuid: uuid, handle: handle)
        }
        let callKitExpected = !shared && (uuid.map { callsBridge.owns($0) } ?? false)
        CallAudioController.shared.beginCall(video: callCameraOn, shared: shared, callKitExpected: callKitExpected)
        // Sideloaded builds may never receive CallKit activation. Keep a fallback
        // that only forces takeover after CallKit has had time to activate.
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if let self, self.activeCall?.id == callID {
                CallAudioController.shared.ensureAlive(forceTakeover: true)
            }
        }
    }

    func deleteCall(_ record: CallRecord) {
        calls.removeAll { $0.id == record.id }
        persist()
    }

    func clearCalls() {
        calls.removeAll()
        persist()
    }

    func panicWipe() {
        destroyAccount()
    }

    func authenticateForDestroy() async -> Bool {
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return false
        }
        return await withCheckedContinuation { continuation in
            ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Hesabı imha etmek için doğrulayın") { ok, _ in
                continuation.resume(returning: ok)
            }
        }
    }

    func signOut(allowSkipWhenRestorePending: Bool = false) async -> Bool {
        guard !signingOut else { return false }
        signingOut = true
        defer { signingOut = false }
        backupDebounceTask?.cancel()
        backupDebounceTask = nil
        flushPersist()
        if !apnsToken.isEmpty {
            await relay.registerPushToken("")
        }

        if backupPendingRestore {
            let restored = await retryPendingBackupRestore()
            if !restored {
                if allowSkipWhenRestorePending && VaultBackupGuard.shouldAllowSafeSignOutWithoutUpload(summary: currentBackupStateSummary()) {
                    showSettings = false
                    showIdentity = false
                    selectedTab = 0
                    conversationChromeIDs = []
                    activeChatID = nil
                    silentWipe(reinitialize: true)
                    return true
                }
                toast = "Şifreli yedek henüz indirilemedi. Mevcut yedeğini korumak için tekrar dene veya yedeği koruyarak çıkış yap."
                return false
            }
        }

        let backedUp = await syncBackupToServer(isSignOut: true)
        guard backedUp else {
            toast = "Yedekleme tamamlanamadı. Veri kaybını önlemek için oturum kapatılmadı. Bağlantını kontrol edip tekrar dene."
            return false
        }
        showSettings = false
        showIdentity = false
        selectedTab = 0
        conversationChromeIDs = []
        activeChatID = nil
        silentWipe(reinitialize: true)
        return true
    }

    func destroyAccount() {
        haptics.softTick()
        withAnimation(KODEMotion.dissolve) { dissolving = true }
        let peers = contacts.filter { !$0.blocked }
        let inbox = ownInbox
        Task { @MainActor in
            for contact in peers {
                await self.transmitAndWait(kind: .accountDestroyed, body: Data("destroyed".utf8), to: contact)
            }
            _ = await AccountClient.deleteAccount(mailbox: inbox)
            await self.relay.purgeAndWait(inbox)
            self.relay.disconnect()
            self.silentWipe(reinitialize: true)
            withAnimation(KODEMotion.snap) { self.dissolving = false }
        }
    }

    private func transmitAndWait(kind: PayloadKind, body: Data, to contact: Contact) async {
        let initiator = PairwiseRole.isInitiator(localID: kodeID, remoteID: contact.id)
        guard var state = sessions[contact.id] ?? Optional(session(for: contact, initiator: initiator)) else { return }
        let payload = InnerPayload(
            kind: kind,
            senderKodeID: kodeID,
            senderAgreementPub: identity.publicIdentity.agreement,
            senderSigningPub: identity.publicIdentity.signing,
            body: body
        )
        guard let packet = try? SealedSender.seal(payload: payload, state: &state, mailboxHex: contact.resolvedInbox) else { return }
        sessions[contact.id] = state
        _ = await relay.putAndWait(mailbox: packet.mailboxHex, id: packet.envelopeID, blob: packet.blob)
    }

    func silentWipe(reinitialize: Bool) {
        backupDebounceTask?.cancel()
        backupDebounceTask = nil
        activeBackupTask?.cancel()
        activeBackupTask = nil
        backupSyncNeedsFollowUp = false
        setBackupPendingRestore(false)
        lastBackupDigest = nil
        backupRev = 0
        circleRecoveryNotified = false
        relay.disconnect()
        if let photo = profile.photoFile { vault.deleteBlob(photo) }
        vault.wipeFiles()
        KeychainStore.wipeAll()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        UNUserNotificationCenter.current().setBadgeCount(0)
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("kode.") && key != InstallBootstrap.marker {
            UserDefaults.standard.removeObject(forKey: key)
        }
        contacts = []
        pendingInvites = []
        feedActivity = []
        incomingBanner = nil
        messages = []
        calls = []
        groups = []
        alanlar = []
        feedItems = []
        feedKeys = [:]
        sessions = [:]
        keptMessageIDs = []
        seenStoryIDs = []
        playedEmojiFXIDs = []
        nudgeMutedChatIDs = []
        pinnedChatIDs = []
        mutedUntil = [:]
        chatLastRead = [:]
        chatDrafts = [:]
        ownedSparkItems = []
        worldRulesAccepted = false
        memberAvatarFiles = [:]
        memberAvatarPreset = [:]
        memberAvatarFrame = [:]
        profile = ProfileState()
        settings = KODESettings()
        invite = nil
        typingContactID = nil
        onboarded = reinitialize ? false : true
        identity.regenerateAfterWipe()
        RelayAuth.configure(privateKey: identity.identity.signingPrivate)
        vault.rotateKeyAfterWipe()
        persist()
        locked = false
        watchOwnInbox()
    }

    func setPIN(_ pin: String, duress: Bool) {
        let salt = PINHasher.randomSalt()
        let hash = PINHasher.hash(pin: pin, salt: salt)
        KeychainStore.set(salt, account: duress ? "pin.duress.salt" : "pin.unlock.salt")
        KeychainStore.set(hash, account: duress ? "pin.duress.hash" : "pin.unlock.hash")
        if !duress { settings.pinLock = true }
        persist()
    }

    func evaluatePIN(_ pin: String) {
        let decision = DuressPIN.evaluate(
            entered: pin,
            unlockHash: KeychainStore.get("pin.unlock.hash"),
            unlockSalt: KeychainStore.get("pin.unlock.salt"),
            duressHash: KeychainStore.get("pin.duress.hash"),
            duressSalt: KeychainStore.get("pin.duress.salt")
        )
        switch decision {
        case .unlock:
            locked = false
            pinEntry = ""
            recentlyUnlockedUntil = Date().addingTimeInterval(2)
        case .silentWipe:
            pinEntry = ""
            silentWipe(reinitialize: true)
        case .reject:
            pinEntry = ""
            toast = "PIN hatalı"
        }
    }

    func unlockBiometric() {
        guard !isAuthenticating else { return }
        if Date() < recentlyUnlockedUntil { return }
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else { return }
        isAuthenticating = true
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "KODE kilidini aç") { ok, _ in
            Task { @MainActor in
                self.isAuthenticating = false
                if ok {
                    self.locked = false
                    self.recentlyUnlockedUntil = Date().addingTimeInterval(2.5)
                }
            }
        }
    }

    func setBiometricLock(_ enabled: Bool) {
        if !enabled {
            settings.biometricLock = false
            persist()
            return
        }
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            settings.biometricLock = false
            toast = "Face ID / Touch ID kullanılamıyor"
            persist()
            return
        }
        isAuthenticating = true
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Face ID kilidini açmak için doğrulayın") { ok, _ in
            Task { @MainActor in
                self.isAuthenticating = false
                if ok {
                    self.settings.biometricLock = true
                    self.recentlyUnlockedUntil = Date().addingTimeInterval(2.5)
                    self.persist()
                } else {
                    self.settings.biometricLock = false
                    self.toast = "Face ID izni verilmedi"
                    self.persist()
                }
            }
        }
    }

    func updateSettings(_ mutate: (inout KODESettings) -> Void) {
        mutate(&settings)
        KODEHaptics.enabled = settings.hapticPattern
        settings.relayURL = Self.liveRelayURL
        settings.demoMode = false
        composerMode = settings.defaultComposer
        persist()
        refreshCoverTraffic()
        applyInterfaceStyle()
        syncPushPreferencesIfNeeded()
        if !relayConnected {
            relay.connect(urlString: Self.liveRelayURL)
        }
        broadcastProfile()
    }

    func clearCache() {
        vault.wipeFiles()
        persist()
        toast = "Önbellek temizlendi"
    }

    /// Older builds could leave an alternate home-screen icon. Reset once to the single primary icon.
    func resetLegacyAlternateIconIfNeeded() {
        guard UIApplication.shared.supportsAlternateIcons else { return }
        guard UIApplication.shared.alternateIconName != nil else { return }
        UIApplication.shared.setAlternateIconName(nil, completionHandler: nil)
    }

    func applyInterfaceStyle() {
        let style: UIUserInterfaceStyle = settings.theme.isLight ? .light : .dark
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
    }

    @discardableResult
    func relayDidReceive(mailbox: String, id: String, blob: Data) -> Bool {
        if FailedEnvelope.shouldSkip(id: id, failedIDs: failedEnvelopeIDs) {
            relay.rememberFailed(id)
            return true
        }
        if isKnownSocialMailbox(mailbox) {
            if ingestGroupBlob(mailbox: mailbox, blob: blob) || ingestAlanRoomBlob(mailbox: mailbox, blob: blob) || ingestAlanMembership(mailbox: mailbox, blob: blob) {
                flushPersist()
                return true
            }
            return noteDecryptFailure(id, mailbox: mailbox)
        }
        if ingestGroupBlob(mailbox: mailbox, blob: blob) {
            flushPersist()
            return true
        }
        if ingestAlanRoomBlob(mailbox: mailbox, blob: blob) {
            flushPersist()
            return true
        }
        var sawContact = false
        for contact in contacts where !contact.blocked {
            sawContact = true
            var state = sessions[contact.id] ?? session(for: contact, initiator: contact.isInitiator)
            if let payload = try? SealedSender.open(blob: blob, state: &state) {
                sessions[contact.id] = state
                if let mid = payload.messageID, messages.contains(where: { $0.id == mid }) {
                    notePeerTraffic(contact.id)
                    noteFriendshipHealed(contact.id, decrypted: true)
                    flushPersist()
                    return true
                }
                ingest(payload, from: contact, envelopeID: id)
                notePeerTraffic(contact.id)
                noteFriendshipHealed(contact.id, decrypted: true)
                if !Self.isEphemeral(payload) {
                    flushPersist()
                }
                return true
            }
        }
        if receiveFriendIntro(blob) {
            flushPersist()
            retryUnknownInbound()
            return true
        }
        switch FriendshipRepair.incoming(decrypted: false, knownContact: sawContact, openedIntro: false) {
        case .retryAfterIntro:
            stashUnknownInbound(mailbox: mailbox, id: id, blob: blob)
            noteRepairNeeded(mailbox: mailbox)
            return true
        case .deliver, .pendingRequest, .drop:
            break
        }
        return noteDecryptFailure(id, mailbox: mailbox)
    }

    private func stashUnknownInbound(mailbox: String, id: String, blob: Data) {
        guard !unknownInbound.contains(where: { $0.id == id }) else { return }
        unknownInbound.append((mailbox, id, blob))
        if unknownInbound.count > 24 {
            unknownInbound.removeFirst(unknownInbound.count - 24)
        }
    }

    private func retryUnknownInbound() {
        let pending = unknownInbound
        unknownInbound.removeAll()
        for item in pending {
            if FailedEnvelope.shouldSkip(id: item.id, failedIDs: failedEnvelopeIDs) { continue }
            let opened = retryStashed(item)
            if !opened {
                _ = noteDecryptFailure(item.id, mailbox: item.mailbox)
            }
        }
    }

    private func retryStashed(_ item: (mailbox: String, id: String, blob: Data)) -> Bool {
        for contact in contacts where !contact.blocked {
            var state = sessions[contact.id] ?? session(for: contact, initiator: contact.isInitiator)
            if let payload = try? SealedSender.open(blob: item.blob, state: &state) {
                sessions[contact.id] = state
                ingest(payload, from: contact)
                notePeerTraffic(contact.id)
                noteFriendshipHealed(contact.id, decrypted: true)
                flushPersist()
                return true
            }
        }
        return receiveFriendIntro(item.blob)
    }

    private func noteRepairNeeded(mailbox: String) {
        beginSilentFriendshipHeal(contactID: nil, mailbox: mailbox)
    }

    func sendFriendIntro(to contact: Contact) {
        var card = handshakeCard()
        card.photoJPEG = profileThumbnail()
        let username = UserDefaults.standard.string(forKey: "kode.username") ?? ""
        guard let blob = try? IntroEnvelope.seal(FriendIntro(card: card, username: username), recipientAgreementPub: contact.agreementPub) else { return }
        let envelopeID = Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) }))
        relay.put(mailbox: contact.resolvedInbox, id: envelopeID, blob: blob)
    }

    private func refreshFriendKeys(username: String, contactID: String) async {
        guard let json = await AccountClient.lookup(username: username),
              let agreementB64 = json["agreementPub"] as? String,
              let signingB64 = json["signingPub"] as? String,
              let agreement = Data(base64Encoded: agreementB64),
              let signing = Data(base64Encoded: signingB64),
              let idx = contacts.firstIndex(where: { $0.id == contactID }) else { return }
        contacts[idx].agreementPub = agreement
        contacts[idx].signingPub = signing
        if let inbox = json["inbox"] as? String, !inbox.isEmpty {
            contacts[idx].inboxToken = inbox
        }
        sessions[contactID] = nil
    }

    private func sendFriendRequest(to contact: Contact) {
        sessions[contact.id] = nil
        _ = session(for: contact, initiator: PairwiseRole.isInitiator(localID: kodeID, remoteID: contact.id))
        sendFriendIntro(to: contact)
        let username = UserDefaults.standard.string(forKey: "kode.username") ?? ""
        transmit(kind: .friendRequest, body: Data(username.utf8), to: contact, replyTo: nil, messageID: nil)
    }

    @discardableResult
    private func receiveFriendIntro(_ blob: Data) -> Bool {
        guard let intro = try? IntroEnvelope.open(
            blob,
            recipientAgreementPrivate: identity.identity.agreementPrivate.rawRepresentation
        ) else { return false }
        let card = intro.card
        guard card.kodeID != kodeID, card.agreementPub.count == 32, card.signingPub.count == 32 else { return false }
        if contacts.first(where: { $0.id == card.kodeID })?.blocked == true { return true }
        let priorFriendship = contacts.first(where: { $0.id == card.kodeID })?.friendship
        saveHandshakeContact(card)
        guard let idx = contacts.firstIndex(where: { $0.id == card.kodeID }) else { return false }
        if !intro.username.isEmpty {
            contacts[idx].username = intro.username
        }
        if priorFriendship == "pendingOut" {
            contacts[idx].friendship = "friends"
            contacts[idx].chatHidden = false
            toast = "Arkadaş oldunuz"
        } else if priorFriendship != "friends" {
            contacts[idx].friendship = "pendingIn"
            contacts[idx].chatHidden = true
            feedActivity.removeAll { $0.kind == "friend" && $0.actorID == card.kodeID }
            feedActivity.insert(
                FeedActivityItem(
                    id: "friend-\(card.kodeID)",
                    postID: card.kodeID,
                    kind: "friend",
                    actorID: card.kodeID,
                    actorName: contacts[idx].shownName,
                    text: "Arkadaşlık isteği",
                    createdAt: Date(),
                    read: false
                ),
                at: 0
            )
        }
        sessions[card.kodeID] = nil
        _ = session(for: contacts[idx], initiator: contacts[idx].isInitiator)
        friendshipKeysUpdatedIDs.insert(card.kodeID)
        noteFriendshipHealed(card.kodeID, decrypted: false)
        if priorFriendship == "friends" || priorFriendship == "pendingOut" {
            sendFriendIntroIfNeeded(to: contacts[idx])
        }
        persist()
        return true
    }

    private func isKnownSocialMailbox(_ mailbox: String) -> Bool {
        let key = mailbox.lowercased()
        if groups.contains(where: { $0.mailbox.lowercased() == key }) { return true }
        for alan in alanlar {
            if alanMembershipMailbox(alan).lowercased() == key { return true }
            for room in alan.rooms where alanRoomMailbox(alan: alan, roomID: room.id).lowercased() == key {
                return true
            }
        }
        return false
    }

    private func noteDecryptFailure(_ id: String, mailbox: String, contactID: String? = nil) -> Bool {
        FailedEnvelope.remember(id, in: &failedEnvelopeIDs, order: &failedEnvelopeOrder)
        persistFailedEnvelopeIDs()
        relay.rememberFailed(id)
        let resolved = contactID ?? peerID(forMailbox: mailbox)
        beginSilentFriendshipHeal(contactID: resolved, mailbox: mailbox)
        return FailedEnvelope.shouldAcknowledge(decryptFailed: true)
    }

    private func peerID(forMailbox mailbox: String) -> String? {
        let key = mailbox.lowercased()
        return contacts.first(where: { $0.resolvedInbox.lowercased() == key })?.id
    }

    func beginSilentFriendshipHeal(contactID: String?, mailbox: String) {
        let resolved = contactID ?? peerID(forMailbox: mailbox)
        let sender = FailedEnvelope.senderKey(contactID: resolved, mailbox: mailbox)
        let targets: [Contact]
        if let resolved, let contact = contacts.first(where: { $0.id == resolved }) {
            targets = [contact]
        } else {
            targets = []
        }
        let pending = targets.filter { !friendshipKeysUpdatedIDs.contains($0.id) }
        for contact in pending {
            friendRepairIDs.insert(contact.id)
            sendFriendIntroIfNeeded(to: contact)
        }
        guard !pending.isEmpty else { return }
        scheduleHealBanner(senderKey: sender, contactIDs: pending.map(\.id))
    }

    private func sendFriendIntroIfNeeded(to contact: Contact) {
        guard FriendshipRepair.shouldSendIntro(lastSent: lastFriendIntroAt[contact.id]) else { return }
        lastFriendIntroAt[contact.id] = Date()
        sendFriendIntro(to: contact)
    }

    private func scheduleHealBanner(senderKey: String, contactIDs: [String]) {
        guard pendingHealBannerSenders.insert(senderKey).inserted else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + FriendshipRepair.healBannerDelay) { [weak self] in
            guard let self else { return }
            self.pendingHealBannerSenders.remove(senderKey)
            let keysUpdated = contactIDs.contains { self.friendshipKeysUpdatedIDs.contains($0) }
            let stillFailing = contactIDs.contains { self.friendRepairIDs.contains($0) }
            let working = contactIDs.contains { self.messagingWorks(with: $0) }
            guard FriendshipRepair.shouldShowRepairBanner(
                introSent: true,
                keysUpdated: keysUpdated,
                decryptStillFailing: stillFailing,
                messagingWorks: working
            ) else { return }
            if FailedEnvelope.shouldShowBanner(senderKey: senderKey, shownThisSession: self.decryptBannerSenders, alreadyFailed: false) {
                self.decryptBannerSenders.insert(senderKey)
                self.decryptNotice = FailedEnvelope.notice
            }
            for id in contactIDs where self.friendRepairIDs.contains(id) {
                self.friendRepairVisibleIDs.insert(id)
            }
        }
    }

    private func noteFriendshipHealed(_ contactID: String, decrypted: Bool) {
        let keysUpdated = friendshipKeysUpdatedIDs.contains(contactID)
        guard FriendshipRepair.shouldClearRepair(keysUpdated: keysUpdated, decrypted: decrypted) else { return }
        friendRepairIDs.remove(contactID)
        friendRepairVisibleIDs.remove(contactID)
        decryptNotice = nil
    }

    private func loadFailedEnvelopeIDs() {
        let stored = UserDefaults.standard.stringArray(forKey: FailedEnvelope.storageKey) ?? []
        failedEnvelopeOrder = stored.map(FailedEnvelope.normalized).filter { !$0.isEmpty }
        failedEnvelopeIDs = Set(failedEnvelopeOrder)
        for id in failedEnvelopeOrder { relay.rememberFailed(id) }
    }

    private func persistFailedEnvelopeIDs() {
        UserDefaults.standard.set(failedEnvelopeOrder, forKey: FailedEnvelope.storageKey)
    }

    func dismissDecryptNotice() {
        decryptNotice = nil
    }

    private func removeDestroyedContact(_ contact: Contact) {
        messages.removeAll { $0.contactID == contact.id }
        calls.removeAll { $0.contactID == contact.id }
        contacts.removeAll { $0.id == contact.id }
        sessions[contact.id] = nil
        pendingInvites.removeAll { $0.peerID == contact.id }
        feedActivity.removeAll { $0.actorID == contact.id }
        let ownedGroups = groups.filter { $0.role(of: contact.id) == .admin }.map(\.id)
        let ownedAlans = alanlar.filter { $0.members.first(where: { $0.id == contact.id })?.role == .admin }.map(\.id)
        for id in ownedGroups {
            if let group = groups.first(where: { $0.id == id }) { leaveGroup(group) }
            toast = "Bu grup silindi"
        }
        for id in ownedAlans {
            if let alan = alanlar.first(where: { $0.id == id }) { leaveAlan(alan) }
            toast = "Bu Alan silindi"
        }
        for idx in groups.indices {
            groups[idx].members.removeAll { $0.id == contact.id }
        }
        for idx in alanlar.indices {
            alanlar[idx].members.removeAll { $0.id == contact.id }
        }
        if activeChatID == contact.id {
            activeChatID = nil
            toast = "Karşı taraf hesabını imha etti"
        }
        persist()
        watchSocialMailboxes()
    }

    @discardableResult
    private func upsertContact(from payload: InnerPayload) -> Contact {
        if let existing = contacts.first(where: { $0.id == payload.senderKodeID }) {
            return existing
        }
        var contact = Contact(
            id: payload.senderKodeID,
            displayName: "",
            statusText: "",
            agreementPub: payload.senderAgreementPub,
            signingPub: payload.senderSigningPub,
            verified: false,
            blockedUnknown: false,
            isDemo: false,
            isInitiator: false
        )
        contact.friendship = "pendingIn"
        contact.chatHidden = true
        contacts.append(contact)
        _ = session(for: contact, initiator: false)
        return contact
    }

    func relayDidChange(connected: Bool) {
        let was = relayConnected
        relayConnected = connected
        relayGaveUp = !connected
        if connected && !was {
            watchOwnInbox()
            flushOutbox()
            retryPendingInvites()
            syncCirclesFromServer()
            registerVoIPTokenIfNeeded()
            registerAPNsTokenIfNeeded()
        }
    }

    func relayDidCircle(event: String, id: String, kind: String, member: String?) {
        if event == "group_deleted" || (event == "alan_deleted" && kind == "alan") || event == "alan_deleted" {
            if kind == "group", let group = groups.first(where: { $0.id == id }) {
                leaveGroup(group)
                toast = "Bu grup silindi"
            }
            if kind == "alan", let alan = alanlar.first(where: { $0.id == id }) {
                leaveAlan(alan)
                toast = "Bu Alan silindi"
            }
            return
        }
        if event == "member_removed", let member {
            dropCircleMember(kind: kind, id: id, identity: member)
        }
    }

    func transmit(
        kind: PayloadKind,
        body: Data,
        to contact: Contact,
        replyTo: String?,
        messageID: String?,
        mailboxOverride: String? = nil,
        ephemeral: Bool = false,
        pushKindOverride: PushNotificationKind? = nil,
        suppressPush: Bool = false,
        pushEventIDOverride: String? = nil
    ) {
        let payload = InnerPayload(
            kind: kind,
            senderKodeID: kodeID,
            senderAgreementPub: identity.publicIdentity.agreement,
            senderSigningPub: identity.publicIdentity.signing,
            body: body,
            replyTo: replyTo,
            messageID: messageID
        )
        if friendRepairIDs.contains(contact.id) {
            sendFriendIntroIfNeeded(to: contact)
        }
        let mailbox = mailboxOverride ?? contact.resolvedInbox
        let contactID = contact.id
        let demo = settings.demoMode
        let started = Date()
        let previous = cryptoTail
        cryptoTail = Task { @MainActor in
            await previous?.value
            let initiator = PairwiseRole.isInitiator(localID: self.kodeID, remoteID: contact.id)
            guard var working = self.sessions[contactID] ?? Optional(self.session(for: contact, initiator: initiator)) else { return }
            let packet: SealedPacket? = await withCheckedContinuation { continuation in
                self.cryptoQueue.async {
                    let sealed = try? SealedSender.seal(payload: payload, state: &working, mailboxHex: mailbox)
                    continuation.resume(returning: sealed)
                }
            }
            self.sessions[contactID] = working
            if let packet {
                if demo {
                    self.markStatus(messageID, .sent)
                } else {
                    if ephemeral {
                        self.relay.put(mailbox: packet.mailboxHex, id: packet.envelopeID, blob: packet.blob, ephemeral: true)
                    } else {
                        self.enqueueOutbox(messageID: messageID, mailbox: packet.mailboxHex, envelopeID: packet.envelopeID, blob: packet.blob)
                        self.flushPersist()
                        let resolvedPushKind = pushKindOverride ?? PushNotificationRules.kind(for: kind, suppress: suppressPush)
                        if !suppressPush, let resolvedPushKind, let toIdentity = self.relayIdentity(for: contact.signingPub) {
                            let eventId = pushEventIDOverride ?? messageID ?? packet.envelopeID
                            Task { await self.relay.sendPushNotify(to: [toIdentity], kind: resolvedPushKind.rawValue, eventId: eventId) }
                        }
                    }
                }
            } else {
                self.markStatus(messageID, .failed)
            }
            DeliveryMetrics.mark("crypto-seal", startedAt: started, detail: kind.rawValue)
        }
    }

    private func enqueueOutbox(messageID: String?, mailbox: String, envelopeID: String, blob: Data) {
        outbox.append(OutboxItem(messageID: messageID, mailbox: mailbox, envelopeID: envelopeID, blob: blob, attempts: 0))
        markStatus(messageID, .sending)
        flushOutbox()
    }

    func flushOutbox() {
        guard !outbox.isEmpty else { return }
        let pending = outbox
        outbox.removeAll()
        for var item in pending {
            item.attempts += 1
            let attempt = item.attempts
            relay.put(mailbox: item.mailbox, id: item.envelopeID, blob: item.blob) { [weak self] ok in
                guard let self else { return }
                if ok {
                    self.markStatus(item.messageID, .sent)
                    self.scheduleRepairCheck(messageID: item.messageID)
                } else if OutboxRetry.shouldRetry(attempt: attempt) {
                    self.outbox.append(item)
                    let delay = OutboxRetry.delaySeconds(afterAttempt: attempt)
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                        self.flushOutbox()
                    }
                } else {
                    self.markStatus(item.messageID, .failed)
                }
            }
        }
    }

    func retryFailed(_ message: ChatMessage) {
        if message.status == .failed, message.contactID.hasPrefix("g:") || message.contactID.hasPrefix("a:") {
            markStatus(message.id, .sending)
            if message.contactID.hasPrefix("g:"), let group = groups.first(where: { "g:\($0.id)" == message.contactID }) {
                sendThreadPayload(threadID: message.contactID, mailbox: group.mailbox, key: group.key, retention: group.retention, text: message.text, replyTo: message.replyTo, kind: "text", groupID: group.id, storeLocal: false)
            } else if let ids = CallChrome.alanRoomIDs(from: message.contactID),
                      let alan = alanlar.first(where: { $0.id == ids.alanID }) {
                let key = GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: ids.roomID)
                let retention = alan.rooms.first(where: { $0.id == ids.roomID })?.retention ?? .hours24
                sendThreadPayload(threadID: message.contactID, mailbox: alanRoomMailbox(alan: alan, roomID: ids.roomID), key: key, retention: retention, text: message.text, replyTo: message.replyTo, kind: "text", alanID: alan.id, roomID: ids.roomID, storeLocal: false)
            }
            return
        }
        guard message.status == .failed, let contact = contacts.first(where: { $0.id == message.contactID }) else { return }
        if message.kind == .invite {
            retryInviteMessage(message, to: contact)
            return
        }
        markStatus(message.id, .sending)
        let kind: PayloadKind
        let body: Data
        switch message.kind {
        case .voice:
            kind = .voice
            body = message.audioFile.flatMap { vault.readBlob($0) } ?? Data()
        case .nudge:
            kind = .nudge
            body = Data("nudge".utf8)
        case .viewOncePhoto, .viewOnceVideo:
            kind = .viewOnce
            body = message.mediaFile.flatMap { vault.readBlob($0) } ?? Data()
        case .feedVideo:
            kind = .feedVideo
            body = Data((message.payloadJSON ?? "").utf8)
        default:
            kind = .text
            body = Data(message.text.utf8)
        }
        transmit(kind: kind, body: body, to: contact, replyTo: message.replyTo, messageID: message.id)
    }

    private func scheduleRepairCheck(messageID: String?) {
        guard let messageID else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + FriendshipRepair.ackTimeout) { [weak self] in
            guard let self else { return }
            guard let message = self.messages.first(where: { $0.id == messageID && $0.outgoing }) else { return }
            guard message.status == .sent || message.status == .sending else { return }
            guard let contact = self.contacts.first(where: { $0.id == message.contactID }) else { return }
            guard FriendshipRepair.senderNeedsRepair(friendship: contact.friendship, oldestUnackedSend: message.createdAt) else { return }
            guard !self.messagingWorks(with: contact.id) else { return }
            self.friendRepairIDs.insert(contact.id)
            self.sendFriendIntroIfNeeded(to: contact)
            self.scheduleHealBanner(
                senderKey: FailedEnvelope.senderKey(contactID: contact.id, mailbox: contact.resolvedInbox),
                contactIDs: [contact.id]
            )
        }
    }

    func markStatus(_ messageID: String?, _ status: DeliveryStatus) {
        guard let messageID, let idx = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[idx].status = status
        persist()
    }

    private func receiveDemo(kind: PayloadKind, body: Data, from contact: Contact) {
        let payload = InnerPayload(
            kind: kind,
            senderKodeID: contact.id,
            senderAgreementPub: contact.agreementPub,
            senderSigningPub: contact.signingPub,
            body: body
        )
        ingest(payload, from: contact)
        persist()
    }

    private static func deterministicIncomingID(contactID: String, kind: PayloadKind, body: Data) -> String {
        var hasher = SHA256()
        hasher.update(data: Data(contactID.utf8))
        hasher.update(data: Data(kind.rawValue.utf8))
        hasher.update(data: body)
        return "det-" + hasher.finalize().prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    private func ingest(_ payload: InnerPayload, from contact: Contact, envelopeID: String? = nil) {
        if payload.kind == .dummy { return }
        if contacts.first(where: { $0.id == contact.id })?.blocked == true { return }
        let now = Date()
        var kind: MessageKind = .text
        var text = String(data: payload.body, encoding: .utf8) ?? ""
        if payload.kind == .text, let control = MessageControl.decode(payload.body) {
            applyControl(control, contactID: contact.id)
            return
        }
        if payload.kind == .text, text.hasPrefix("kode-delete:") {
            let id = String(text.dropFirst("kode-delete:".count))
            tombstone(id, contactID: contact.id)
            return
        }
        if payload.kind == .text,
           let json = try? JSONSerialization.jsonObject(with: payload.body) as? [String: String],
           let id = json["id"], let edited = json["text"],
           let idx = messages.firstIndex(where: { $0.id == id && $0.contactID == contact.id }) {
            messages[idx].text = edited
            messages[idx].payloadJSON = "{\"edited\":true}"
            persist()
            return
        }
        if payload.kind == .text, let envelope = LinkPreviewWire.unpack(payload.body) {
            text = envelope.text
        }
        if payload.kind == .text, let quote = FeedQuoteWire.unpack(payload.body) {
            text = quote.body
            if quote.spark {
                playSparkCollect(messageID: payload.messageID ?? quote.postID, credit: true)
            }
        }
        var audio: String?
        var media: String?
        var duration: TimeInterval = 0
        var waveform: [Float] = []
        if handleSocialPayload(payload, from: contact) { return }
        switch payload.kind {
        case .voice:
            kind = .voice
            text = "Sesli not"
            audio = vault.writeBlob(payload.body, name: "voice-\(UUID().uuidString).m4a")
            duration = HapticsAudio.duration(of: payload.body)
            waveform = VoiceNoteFormat.fallbackBars(seed: audio ?? payload.senderKodeID)
        case .nudge:
            kind = .nudge
            text = "⚡ Lightning geldi"
        case .viewOnce:
            if let wire = try? JSONDecoder().decode(ViewOncePhotoWire.self, from: payload.body) {
                Task { await self.ingestViewOncePhoto(wire, from: contact, messageID: payload.messageID) }
                return
            }
            kind = .viewOncePhoto
            text = ViewOncePhoto.bubbleLabel
            media = vault.writeBlob(payload.body, name: "once-\(UUID().uuidString).jpg")
        case .screenshotAlert:
            kind = .system
            text = "Ekran görüntüsü alındı"
        case .typing:
            applyTyping(payload.body, from: contact)
            return
        case .reaction:
            if let signal = try? JSONDecoder().decode(ReactionSignal.self, from: payload.body) {
                let idx = messages.firstIndex(where: { $0.id == signal.messageID && $0.contactID == contact.id })
                    ?? messages.firstIndex(where: { $0.id == signal.messageID })
                if let idx {
                    messages[idx].reaction = signal.emoji
                    persist()
                }
            }
            return
        case .viewOnceOpened:
            let id = String(data: payload.body, encoding: .utf8) ?? payload.messageID ?? ""
            if let idx = messages.firstIndex(where: { $0.id == id && $0.contactID == contact.id && $0.outgoing }) {
                markViewOnceDestroyed(at: idx)
            }
            return
        case .videoNote:
            guard let wire = VideoNoteWire.decode(payload.body) else { return }
            kind = wire.viewOnce ? .viewOnceVideo : .videoNote
            text = wire.viewOnce ? "Tek izlenmelik video" : "Video not"
            media = vault.writeBlob(wire.mp4, name: "video-\(UUID().uuidString).mp4")
            duration = wire.duration
        case .feedVideo:
            guard let card = try? JSONDecoder().decode(FeedVideoCard.self, from: payload.body) else { return }
            kind = .feedVideo
            text = card.title
            let incomingFeedID = payload.messageID ?? envelopeID ?? Self.deterministicIncomingID(contactID: contact.id, kind: payload.kind, body: payload.body)
            if messages.contains(where: { $0.id == incomingFeedID }) { return }
            transmit(kind: .receipt, body: Data(incomingFeedID.utf8), to: contact, replyTo: nil, messageID: nil)
            messages.append(
                ChatMessage(
                    id: incomingFeedID,
                    contactID: contact.id,
                    kind: .feedVideo,
                    text: card.title,
                    audioFile: nil,
                    mediaFile: nil,
                    outgoing: false,
                    createdAt: now,
                    expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
                    status: .delivered,
                    replyTo: payload.replyTo,
                    reaction: payload.reaction,
                    listened: true,
                    collapsed: false,
                    payloadJSON: String(data: payload.body, encoding: .utf8)
                )
            )
            presentIncoming(from: contact, preview: card.title)
            postDecryptedDMNotification(from: contact, messageID: incomingFeedID, preview: card.title, isMention: false)
            return
        case .receipt:
            if let control = MessageControl.decode(payload.body), (control.op == "pin" || control.op == "unpin") {
                applyIncomingPin(conversationID: contact.id, messageID: control.id, pinned: control.op == "pin")
                return
            }
            if let control = MessageControl.decode(payload.body), control.op == "read" {
                if PrivacyShare.canSeePeer(localEnabled: settings.readReceipts),
                   let idx = messages.firstIndex(where: { $0.id == control.id && $0.outgoing }) {
                    messages[idx].status = .read
                    persist()
                }
                return
            }
            if let id = String(data: payload.body, encoding: .utf8),
               let idx = messages.firstIndex(where: { $0.id == id && $0.outgoing }) {
                messages[idx].status = .delivered
                notePeerTraffic(contact.id)
                noteFriendshipHealed(contact.id, decrypted: true)
            }
            return
        case .voiceListened:
            if let id = String(data: payload.body, encoding: .utf8) {
                markSenderTelsizListened(id == "voice" ? (messages.last(where: { $0.contactID == contact.id && $0.outgoing && $0.kind == .voice })?.id ?? id) : id)
            }
            return
        case .callSignal:
            handleCallSignal(payload.body, from: contact)
            return
        case .friendRequest:
            if let idx = contacts.firstIndex(where: { $0.id == contact.id }) {
                if let username = String(data: payload.body, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !username.isEmpty {
                    contacts[idx].username = username
                }
                if contacts[idx].friendship != "friends" {
                    contacts[idx].friendship = "pendingIn"
                    contacts[idx].chatHidden = true
                } else {
                    contacts[idx].chatHidden = false
                }
            }
            feedActivity.insert(FeedActivityItem(
                id: "friend-\(contact.id)",
                postID: contact.id,
                kind: "friend",
                actorID: contact.id,
                actorName: contact.shownName,
                text: "Arkadaşlık isteği",
                createdAt: Date(),
                read: false
            ), at: 0)
            persist()
            return
        case .friendAccept:
            if let idx = contacts.firstIndex(where: { $0.id == contact.id }) {
                contacts[idx].friendship = "friends"
                contacts[idx].chatHidden = false
                noteFriendshipHealed(contact.id, decrypted: true)
                persist()
            }
            if FriendshipRepair.canShowAccepted(persistedFriendship: contacts.first(where: { $0.id == contact.id })?.friendship) {
                toast = "\(contact.shownName) isteği kabul etti"
            }
            broadcastProfile()
            return
        case .intro:
            applyProfileCard(nil, from: contact)
            return
        case .profile:
            if let shared = try? JSONDecoder().decode(SharedProfile.self, from: payload.body) {
                applySharedProfile(shared, from: contact)
            } else if let card = try? JSONDecoder().decode(ProfileCard.self, from: payload.body) {
                applyProfileCard(card, from: contact)
            }
            return
        case .accountDestroyed:
            removeDestroyedContact(contact)
            return
        default:
            break
        }
        if let live = contacts.first(where: { $0.id == contact.id }), !live.blocked, live.friendship == "friends" || live.friendship.isEmpty {
            unhideChat(for: contact.id)
        }
        let incomingID = payload.messageID ?? envelopeID ?? Self.deterministicIncomingID(contactID: contact.id, kind: payload.kind, body: payload.body)
        if messages.contains(where: { $0.id == incomingID }) { return }
        transmit(kind: .receipt, body: Data(incomingID.utf8), to: contact, replyTo: nil, messageID: nil)
        messages.append(hydrateMediaMessage(
            ChatMessage(
                id: incomingID,
                contactID: contact.id,
                kind: kind,
                text: text,
                audioFile: audio,
                mediaFile: media,
                outgoing: false,
                createdAt: now,
                expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
                status: .delivered,
                replyTo: payload.replyTo,
                reaction: payload.reaction,
                listened: false,
                collapsed: false,
                duration: duration,
                waveform: waveform,
                payloadJSON: payload.kind == .text ? String(data: payload.body, encoding: .utf8) : nil
            )
        ))
        if kind == .nudge {
            handleIncomingNudge(from: contact)
        } else {
            if kind == .voice, activeChatID == contact.id, let incoming = messages.last, incoming.kind == .voice {
                playVoice(incoming)
            }
            let stickerPreview = KODEStickerWire.previewText(for: text)
            if stickerPreview != nil, !isChatMuted(contact.id) {
                haptics.playMistikEffectSound()
            }
            let mentioned = MentionParse.mentioned(text: text, myName: profile.displayName)
            let shown = CommunityCardWire.visibleCaption(text)
            let notifPreview = kind == .voice ? "🎤 Ses İzi" : (stickerPreview ?? shown)
            if mentioned || !isChatMuted(contact.id) {
                presentIncoming(from: contact, preview: stickerPreview ?? shown)
            }
            postDecryptedDMNotification(from: contact, messageID: incomingID, preview: notifPreview, isMention: mentioned)
        }
    }

    private func presentIncoming(from contact: Contact, preview: String) {
        guard activeChatID != contact.id else { return }
        if let active = activeChatID, active.hasPrefix("g:") || active.hasPrefix("a:") {
            let inGroup = groups.contains { "g:\($0.id)" == active && $0.members.contains(where: { $0.id == contact.id }) }
            let inAlan = alanlar.contains { alan in
                active.hasPrefix("a:\(alan.id):") && alan.members.contains(where: { $0.id == contact.id })
            }
            if inGroup || inAlan { return }
        }
        incomingBanner = IncomingBanner(
            contactID: contact.id,
            name: contact.shownName,
            preview: settings.hideNotificationPreview ? "Yeni şifreli mesaj" : preview
        )
        haptics.softTick()
        haptics.playEffectSound("fx-notify")
        let shown = contact.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, self.incomingBanner?.contactID == shown else { return }
            self.incomingBanner = nil
        }
    }

    private func handleCallSignal(_ body: Data, from contact: Contact) {
        guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: String],
              let type = json["type"], let callID = json["callId"] else { return }
        switch type {
        case "ring":
            if contact.blocked { return }
            if incomingCall?.id == callID || activeCall?.id == callID { return }
            let room = json["room"].flatMap { $0.isEmpty ? nil : $0 } ?? CallFrame.roomID(callID: callID)
            callRoom = room
            if let encoded = json["callKey"], let key = Data(base64Encoded: encoded), key.count == 32 {
                callKey = key
            }
            if let cw = json["callWallpaper"], let idx = contacts.firstIndex(where: { $0.id == contact.id }) {
                contacts[idx].callWallpaperEnabled = (cw != "none")
                contacts[idx].callWallpaperStyle = (cw == "none" ? nil : cw)
            }
            incomingCall = CallRecord(
                id: callID,
                contactID: contact.id,
                contactName: contact.displayName,
                outgoing: false,
                missed: true,
                startedAt: Date(),
                duration: 0,
                relayed: false,
                expiresAt: AutoDestructEngine.expiry(createdAt: Date(), interval: .twentyFourHours)
            )
            callPhase = "incoming"
            relay.setPollWait(200)
            if PresenceRules.shouldRingIncomingCall(local: profile.presence.kind) {
                let ringtone = callSparkCharacter(contactID: contact.id)?.ringtoneFilename.replacingOccurrences(of: ".caf", with: "") ?? "kode-ringtone"
                haptics.playCallTone(ringtone, loop: true)
                haptics.nudgeBurst()
                reportIncomingCallIfNeeded(callID: callID, name: contact.shownName)
            } else if let missed = incomingCall {
                incomingCall = nil
                callPhase = ""
                if settings.callLogRule == .twentyFourHours, Self.shouldRecordInCallHistory(contactID: missed.contactID) {
                    calls.insert(missed, at: 0)
                }
                noteMissedCall(missed)
                persist()
            }
        case "answer":
            if activeCall?.id == callID, callPhase == "connecting" || callPhase == "active" { return }
            if let room = json["room"], !room.isEmpty { callRoom = room }
            if let encoded = json["callKey"], let key = Data(base64Encoded: encoded), key.count == 32 {
                callKey = key
            }
            if let cw = json["callWallpaper"], let idx = contacts.firstIndex(where: { $0.id == contact.id }) {
                contacts[idx].callWallpaperEnabled = (cw != "none")
                contacts[idx].callWallpaperStyle = (cw == "none" ? nil : cw)
            }
            callPhase = "connecting"
            callConnectedAt = nil
            callSession.markAnsweredByCaller()
            relay.setPollWait(200)
            // Stop ringback before CallKit/CallAudioController activates .playAndRecord.
            haptics.stopCallTone()
            haptics.softTick()
            startCallAudio(with: contact)
        case "decline":
            ringTimeout?.cancel()
            haptics.stopCallTone()
            if let uuid = UUID(uuidString: callID) {
                callsBridge.end(uuid: uuid)
            }
            stopCallAudio()
            haptics.playCallTone("tone-ended", loop: false)
            if incomingCall?.id == callID { incomingCall = nil }
            if var record = activeCall, record.id == callID {
                record.missed = true
                if settings.callLogRule == .twentyFourHours, Self.shouldRecordInCallHistory(contactID: record.contactID) { calls.insert(record, at: 0) }
                noteMissedCall(record)
                activeCall = nil
                callMinimized = false
            }
            callPhase = ""
            toast = "Arama reddedildi"
            persist()
        case "hangup":
            ringTimeout?.cancel()
            haptics.stopCallTone()
            callConnectedAt = nil
            if let uuid = UUID(uuidString: callID) {
                callsBridge.end(uuid: uuid)
            }
            stopCallAudio()
            haptics.playCallTone("tone-ended", loop: false)
            if incomingCall?.id == callID { incomingCall = nil }
            if activeCall?.id == callID {
                activeCall = nil
                callMinimized = false
            }
            callPhase = ""
        case "media-key":
            if let raw = json["epoch"], let epoch = UInt32(raw), callKey.count == 32,
               (json["room"] == nil || json["room"] == callRoom) {
                mediaEpoch = epoch
                let key = CallMediaKey.derive(callKey: callKey, room: callRoom, epoch: epoch)
                sfu.rotateMediaKey(key, epoch: epoch)
            }
        default:
            break
        }
    }

    private static func isEphemeral(_ payload: InnerPayload) -> Bool {
        if payload.kind == .typing || payload.kind == .dummy { return true }
        guard payload.kind == .callSignal,
              let json = try? JSONSerialization.jsonObject(with: payload.body) as? [String: String],
              let type = json["type"] else { return payload.kind == .callSignal }
        return type == "audio" || type == "ring" || type == "answer"
    }

    func takeEmojiEffect(for message: ChatMessage) -> EmojiEffect? {
        if ChatRenderRules.isLegacyNudge(kind: message.kind.rawValue, text: message.text) { return nil }
        if let effect = messageEmojiEffect(message), markEmojiFXPlayed(message.id) {
            haptics.playEffectSound(effect.soundName)
            return effect
        }
        return nil
    }

    private func messageEmojiEffect(_ message: ChatMessage) -> EmojiEffect? {
        if let quote = message.payloadJSON.flatMap({ FeedQuoteWire.unpack(Data($0.utf8)) }),
           let effect = EmojiEffect.detect(in: quote.body) {
            return effect
        }
        return EmojiEffect.detect(in: message.text)
    }

    @discardableResult
    private func markEmojiFXPlayed(_ key: String) -> Bool {
        guard !playedEmojiFXIDs.contains(key) else { return false }
        playedEmojiFXIDs.insert(key)
        UserDefaults.standard.set(Array(playedEmojiFXIDs.suffix(400)), forKey: "kode.playedEmojiFX")
        return true
    }

    func consumePendingNudge(for chatID: String) {
        guard pendingNudgeChatIDs.contains(chatID) else { return }
        pendingNudgeChatIDs.remove(chatID)
        guard let contact = contacts.first(where: { $0.id == chatID }) else { return }
        playNudgeBurst(from: contact)
    }

    private func handleIncomingNudge(from contact: Contact) {
        if isNudgeMuted(contact.id) { return }
        if activeChatID == contact.id {
            playNudgeBurst(from: contact)
        } else {
            pendingNudgeChatIDs.insert(contact.id)
            incomingBanner = IncomingBanner(
                contactID: contact.id,
                name: contact.shownName,
                preview: "Lightning",
                isNudge: true
            )
            if usesSparkAvatar(contact: contact) {
                playNudgeBurst(from: contact)
            } else {
                playClassicNudge(spark: false)
            }
            let shown = contact.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
                guard let self, self.incomingBanner?.contactID == shown else { return }
                self.incomingBanner = nil
            }
        }
    }

    func usesSparkAvatar(personID: String? = nil, contact: Contact? = nil) -> Bool {
        if let contact {
            return SparkStoreCatalog.isSparkPremiumPreset(contact.avatarPreset)
        }
        if personID == nil || personID == kodeID {
            return profile.avatarPreset.isSparkPremium
        }
        return SparkStoreCatalog.isSparkPremiumPreset(avatarPreset(personID: personID))
    }

    /// Vibration send buttons use the Sparkle Mıstık icon only while the local user
    /// owns Sparkle Mıstık and is actively showing it as the profile avatar.
    var usesSparkleMistikVibrationIcon: Bool {
        ownedSparkItems.contains(SparkStoreCatalog.mistikAvatarItemID)
            && profile.avatarPreset == .mistik
            && profile.photoFile == nil
    }

    func usesMistikAvatar(personID: String? = nil, contact: Contact? = nil) -> Bool {
        if let contact {
            return SparkStoreCatalog.isMistikPreset(contact.avatarPreset)
        }
        if personID == nil || personID == kodeID {
            return profile.avatarPreset == .mistik
        }
        return SparkStoreCatalog.isMistikPreset(avatarPreset(personID: personID))
    }

    func sparkCharacterAvatar(personID: String? = nil, contact: Contact? = nil) -> SparkCharacterID? {
        if let contact {
            return SparkStoreCatalog.character(forPreset: contact.avatarPreset)
        }
        if personID == nil || personID == kodeID {
            return profile.avatarPreset.sparkCharacter
        }
        return SparkStoreCatalog.character(forPreset: avatarPreset(personID: personID))
    }

    /// Returns the call screen theme/wallpaper selected by the remote participant in their Stüdyom
    /// (defaults to their active Spark character if they didn't pick a different one).
    /// Both caller and callee always see the OTHER participant's chosen call screen.
    func resolvedPeerCallTheme(contactID: String) -> SparkCallWallpaperStyle? {
        if contactID.hasPrefix("g:") || contactID.hasPrefix("a:") { return nil }
        return contacts.first(where: { $0.id == contactID })?.effectiveCallWallpaper
    }

    /// Returns the Spark character to animate for a 1:1 call based on the remote participant's call theme.
    func callSparkCharacter(contactID: String) -> SparkCharacterID? {
        resolvedPeerCallTheme(contactID: contactID)?.character
    }

    /// True for normal 1:1 calls when either caller or local user equips Sparkle Mıstık.
    func callUsesMistikAnimation(contactID: String) -> Bool {
        callSparkCharacter(contactID: contactID) == .mistik
    }

    private func playClassicNudge(spark: Bool, mistik: Bool = false, character: SparkCharacterID? = nil, from contact: Contact? = nil) {
        let effectiveChar = character ?? (mistik ? .mistik : nil)
        let chatMuted = contact.map { isChatMuted($0.id) || isNudgeMuted($0.id) } ?? false
        if let ch = effectiveChar {
            let allowSound = !chatMuted && !CallAudioController.sessionHeld
            if ch == .mistik {
                if settings.hapticPattern || settings.nudgeEnabled {
                    haptics.playMistikNudgeBurst(playSound: allowSound)
                } else if allowSound {
                    haptics.playEffectSound("fx-mistik-nudge")
                }
            } else {
                if settings.hapticPattern || settings.nudgeEnabled {
                    haptics.sparkCharacterNudgeBurst(ch)
                }
                if allowSound {
                    haptics.playSparkCharacterNudgeSound(ch)
                }
            }
        } else {
            if settings.hapticPattern || settings.nudgeEnabled { haptics.nudgeBurst() }
            if spark {
                SparkSignatureEngine.shared.playSparkla(character: nil)
            } else {
                haptics.playNudgeSound()
            }
        }
        if settings.shakeAnimation, !settings.reduceMotion {
            nudgeShake = true
            nudgeShakeTrigger += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.nudgeShake = false
            }
        }
        guard (spark || effectiveChar != nil), let contact else {
            nudgeBurst = nil
            return
        }
        let duration: TimeInterval = effectiveChar != nil ? 2.25 : 1.7
        let shownSender: String
        if let ch = effectiveChar {
            shownSender = contact.id != kodeID ? contact.shownName : (profile.displayName.isEmpty ? ch.displayName : profile.displayName)
        } else {
            shownSender = contact.shownName
        }
        nudgeBurst = NudgeBurstState(
            contactID: contact.id,
            name: shownSender,
            trigger: (nudgeBurst?.trigger ?? 0) + 1,
            spark: true,
            mistik: effectiveChar == .mistik,
            sparkCharacter: effectiveChar
        )
        let currentTrigger = nudgeBurst?.trigger
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            if self?.nudgeBurst?.trigger == currentTrigger {
                self?.nudgeBurst = nil
            }
        }
    }

    private func playNudgeBurst(from contact: Contact) {
        let ch = sparkCharacterAvatar(contact: contact)
        playClassicNudge(spark: usesSparkAvatar(contact: contact), mistik: ch == .mistik, character: ch, from: contact)
    }

    func openIncomingBanner() {
        guard let banner = incomingBanner else { return }
        incomingBanner = nil
        showFeedActivity = false
        if let groupID = CallChrome.groupID(from: banner.contactID) {
            selectedTab = 0
            pendingOpenChatID = nil
            pendingOpenGroupID = groupID
        } else if let room = CallChrome.alanRoomIDs(from: banner.contactID) {
            selectedTab = 2
            pendingOpenAlanID = room.alanID
            pendingOpenRoomID = room.roomID
        } else if banner.contactID.hasPrefix("a:") {
            selectedTab = 2
            pendingOpenAlanID = String(banner.contactID.dropFirst(2))
        } else {
            selectedTab = 0
            pendingOpenGroupID = nil
            if contacts.contains(where: { $0.id == banner.contactID }) {
                activeChatID = banner.contactID
                pendingOpenChatID = banner.contactID
            } else {
                pendingOpenChatID = nil
            }
        }
    }

    func triggerNudge() {
        guard let chatID = activeChatID, let contact = contacts.first(where: { $0.id == chatID }) else { return }
        playNudgeBurst(from: contact)
    }

    func screenshotTaken() {
        let viewing = viewingViewOnceID != nil
        guard (settings.screenshotAlerts || viewing), let chat = activeChatID, let contact = contacts.first(where: { $0.id == chat }) else { return }
        transmit(kind: .screenshotAlert, body: Data("screenshot".utf8), to: contact, replyTo: nil, messageID: nil)
        let now = Date()
        messages.append(
            ChatMessage(
                id: UUID().uuidString,
                contactID: contact.id,
                kind: .system,
                text: "Ekran görüntüsü alındı",
                audioFile: nil,
                mediaFile: nil,
                outgoing: true,
                createdAt: now,
                expiresAt: AutoDestructEngine.expiry(createdAt: now, interval: settings.defaultDestruct),
                status: .delivered,
                replyTo: nil,
                reaction: nil,
                listened: true,
                collapsed: false
            )
        )
        persist()
        toast = "Ekran görüntüsü uyarısı gönderildi"
    }

    private func applyTyping(_ body: Data, from contact: Contact) {
        let raw = String(data: body, encoding: .utf8) ?? ""
        let state = TypingState(rawValue: raw) ?? .idle
        if state == .idle {
            if typingContactID == contact.id {
                typingContactID = nil
                typingState = .idle
            }
            typingExpiry[contact.id] = nil
            return
        }
        typingContactID = contact.id
        typingState = state
        noteThreadTyping(threadID: contact.id, senderID: contact.id, name: contact.shownName, state: state)
    }

    func noteThreadTyping(threadID: String, senderID: String, name: String, state: TypingState) {
        var current = threadTyping[threadID] ?? []
        current.removeAll { $0.id == senderID }
        if state != .idle {
            current.append((senderID, name))
        }
        threadTyping[threadID] = current
        if threadID == typingContactID || !(threadID.hasPrefix("g:") || threadID.hasPrefix("a:")) {
            typingContactID = current.isEmpty ? nil : threadID
            typingState = current.isEmpty ? .idle : state
        }
        let until = Date().addingTimeInterval(ActivitySignal.expire)
        typingExpiry[threadID + senderID] = until
        DispatchQueue.main.asyncAfter(deadline: .now() + ActivitySignal.expire) { [weak self] in
            guard let self else { return }
            if self.typingExpiry[threadID + senderID] == until {
                self.noteThreadTyping(threadID: threadID, senderID: senderID, name: name, state: .idle)
            }
        }
    }

    private func startPurgeLoop() {
        purgeTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.purgeExpired() }
        }
        purgeExpired()
    }

    func purgeExpired() {
        let now = Date()
        let expiredMessages = messages.filter { !keepsMessage($0, now: now) }
        for msg in expiredMessages {
            if let file = msg.audioFile { vault.deleteBlob(file) }
            if let file = msg.mediaFile { vault.deleteBlob(file) }
        }
        messages.removeAll { !keepsMessage($0, now: now) }
        pruneStalePinsAndPolls()
        calls.removeAll { !Self.shouldRecordInCallHistory(contactID: $0.contactID) }
        if settings.callLogRule == .twentyFourHours {
            calls.removeAll { now >= $0.expiresAt }
        }
        persist()
    }

    private func refreshCoverTraffic() {
        coverTimer?.invalidate()
        guard settings.coverTraffic else { return }
        scheduleCover()
    }

    private func scheduleCover() {
        let delay = CoverTraffic.nextDelay()
        coverTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.emitCover()
                self?.scheduleCover()
            }
        }
    }

    private func emitCover() {
        guard settings.coverTraffic, !settings.demoMode, let contact = contacts.first else { return }
        guard let blob = try? SealedSender.dummyBlob() else { return }
        let mailbox = contact.resolvedInbox
        let id = Hex.encode(Data((0..<16).map { _ in UInt8.random(in: 0...255) }))
        relay.put(mailbox: mailbox, id: id, blob: blob)
    }

    private func observeLifecycle() {
        screenshotObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.userDidTakeScreenshotNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.screenshotTaken() }
        }
        screenCaptured = UIScreen.main.isCaptured
        captureObserver = NotificationCenter.default.addObserver(
            forName: UIScreen.capturedDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.screenCaptured = UIScreen.main.isCaptured
            }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                // Face ID sheet makes the scene inactive. Do not lock here.
                if self.settings.hideAppSwitcher { self.switcherShield = true }
            }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.enteredBackground = true
                self.appIsActive = false
                self.heartbeatTimer?.invalidate()
                self.backgroundedAt = Date()
                self.refreshPresenceLifecycle()
                self.flushPersist()
                self.syncBackupInBackground()
                if self.settings.hideAppSwitcher { self.switcherShield = true }
            }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.switcherShield = false
                self.appIsActive = true
                self.startHeartbeat()
                self.noteUserActivity()
                self.purgeExpired()
                self.relay.ensureConnected()
                self.relay.keepWarm()
                self.watchSocialMailboxes()
                self.flushOutbox()
                self.retryPendingInvites()
                guard self.enteredBackground else { return }
                self.enteredBackground = false
                if self.isAuthenticating || Date() < self.recentlyUnlockedUntil { return }
                if self.settings.pinLock || self.settings.biometricLock {
                    let elapsed = Date().timeIntervalSince(self.backgroundedAt ?? Date())
                    if elapsed >= self.settings.lockTimeout.seconds {
                        self.locked = true
                    }
                }
            }
        }
    }

    private func notify(body: String) {
        guard PresenceRules.shouldNotify(local: profile.presence.kind) else { return }
        let content = UNMutableNotificationContent()
        content.title = "KODE"
        content.body = body
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}
