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

/// Navigation and chrome state kept beside AppModel so open-chat, tab, and
/// conversation chrome have one owner. AppModel forwards these properties.
@MainActor
final class AppNavigationState: ObservableObject {
    @Published var selectedTab = 0
    @Published var chatsHubSection: ChatsHubSection = .messages
    @Published var pendingOpenChatID: String?
    @Published var pendingOpenGroupID: String?
    @Published var pendingOpenAlanID: String?
    @Published var conversationChromeIDs: Set<String> = []
    @Published var showsAlanList = true
}

@MainActor
final class AppModel: ObservableObject, RelayClientDelegate {
    let navigation = AppNavigationState()
    @Published var onboarded = false
    @Published var locked = false
    @Published var switcherShield = false
    @Published var profile = ProfileState()
    @Published var settings = KODESettings()
    @Published var lowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
    /// Ambient motion pauses for Güç tasarrufu or iOS Low Power Mode. Lightning ignores this.
    var pausesAmbientMotion: Bool { settings.powerSaving || lowPowerModeEnabled }
    var powerSavingToggleOn: Bool { pausesAmbientMotion }
    @Published var contacts: [Contact] = []
    /// Örnek ve bilinen kişi seviyeleri. Çerçeve yuvası boş kalmasın diye yüzlerde okunur.
    var peerProfileLevels: [String: Int] = [:]
    @Published var messages: [ChatMessage] = [] {
        didSet { messageQueryCache.removeAll(keepingCapacity: true) }
    }
    var messageQueryCache: [String: [ChatMessage]] = [:]
    @Published var calls: [CallRecord] = []
    var selectedTab: Int {
        get { navigation.selectedTab }
        set {
            if newValue == 1 {
                navigation.chatsHubSection = .people
                navigation.selectedTab = 0
            } else if [0, 2, 3, 4].contains(newValue) {
                navigation.selectedTab = newValue
            } else {
                // Tabs 0, 2, 3, 4 are the only pages MainTabView draws.
                // Any other value hides every page and leaves a blank screen.
                navigation.selectedTab = 0
            }
            objectWillChange.send()
        }
    }
    var chatsHubSection: ChatsHubSection {
        get { navigation.chatsHubSection }
        set { navigation.chatsHubSection = newValue; objectWillChange.send() }
    }
    @Published var chatsHubQuery = ""
    @Published var worldHubSection: WorldHubSection = .feed
    @Published var showOwnProfileCard = false
    var showsAlanList: Bool {
        get { navigation.showsAlanList }
        set {
            navigation.showsAlanList = newValue
            objectWillChange.send()
        }
    }
    @Published var alanCreateRequest = 0
    @Published var alanListResetTick = 0
    @Published var viewingAlanID: String?
    @Published var viewingAlanDetail = false
    @Published var scrollToTopTick = 0
    @Published var groups: [KodeGroup] = []
    @Published var alanlar: [KodeAlan] = []
    @Published var alanCoverHQ: [String: Data] = [:]
    @Published var alanCoverImages: [String: UIImage] = [:]
    var alanCoverSaveGeneration: [String: Int] = [:]
    @Published var feedItems: [KodeFeedItem] = []
    @Published var regionBlocked = false
    @Published var groupRemoteVideoTracks: [RTCVideoTrack] = []
    @Published var alanMasaPresentation: AlanMasaPresentation = .orta
    @Published var masaSeatJoinedAt: [String: Date] = [:]
    @Published var masaPreferredSeat: Int?
    @Published var masaConnectingAlanID: String?
    @Published var masaConnectStatus: String?
    @Published var previewAlanMasaID: String?
    @Published var pinnedAlanIDs: [String] = UserDefaults.standard.stringArray(forKey: "kode.pinnedAlanIDs") ?? []
    /// En son oluşturulan veya katılınan Alan.
    @Published var latestAlanID: String? = UserDefaults.standard.string(forKey: "kode.latestAlanID")
    @Published var latestAlanIsNew: Bool = UserDefaults.standard.bool(forKey: "kode.latestAlanIsNew")
    /// Son açılan Alan; uygulama yeniden açılınca Alanlar sekmesi buna döner.
    @Published var lastVisitedAlanID: String? = UserDefaults.standard.string(forKey: "kode.lastVisitedAlanID")
    var rosterSummaries: [String: (RosterSummary, Date)] = [:]
    @Published var demoRoomOccupancy: [String: RosterSummary] = [:]
    @Published var pinnedThreadMessages: [String: [String]] = [:]
    var feedKeys: [String: Data] = [:]
    var pendingFeedNotices: [FeedNotice] = []
    var historyRequestedAt: [String: Date] = [:]
    @Published var showNowPlaying = false
    @Published var showSpark = false
    /// Spark sekmesindeki Mağaza, Stüdyom ile açılsın.
    @Published var sparkHubStartsInStudio = false
    @Published var showFeedCreateSheet = false
    @Published var showNewPost = false
    @Published var showStoryCreator = false
    /// Quick-share entry from the create sheet: "camera", "gallery", "text", or nil.
    var pendingStoryStart: String? = nil
    var pendingPostStart: String? = nil
    @Published var storyAudienceWorld = false
    @Published var storyAudienceCloseFriends = false
    @Published var pinnedMessageIDs: [String: String] = [:]
    @Published var threadPolls: [String: KodePollState] = [:]
    @Published var closeFriendIDs: Set<String> = []
    var feedItemKeys: [String: Data] = [:]
    var pendingBackgroundPushEventID: String? = nil
    var pendingBackgroundPushKind: String? = nil
    @Published var showWorldViewer = false
    @Published var showWorldRules = false
    @Published var worldRulesAccepted = UserDefaults.standard.bool(forKey: "kode.worldRulesAccepted")
    @Published var worldStories: [WorldStory] = []
    @Published var worldCursor: String?
    @Published var worldLoading = false
    @Published var worldBlockedIDs: Set<String> = []
    @Published var showCallHistory = false
    @Published var showSettings = false
    @Published var showIdentity = false
    @Published var showFeedActivity = false
    @Published var incomingBanner: IncomingBanner?
    @Published var callMuted = false
    @Published var remotePeerMuted = false
    @Published var callDeafened = false
    var micMutedBeforeDeafen = false
    @Published var callSpeaker = false
    @Published var callBluetooth = false
    @Published var callAudioOutput: CallAudioOutput = .receiver
    @Published var callHeadsetAvailable = false
    @Published var callCameraOn = false
    @Published var callScreenOn = false
    @Published var screenShareStartedAt: Date?
    var screenShareActivity: Activity<ScreenShareAttributes>?
    var screenShareWatch: Timer?
    var screenShareWatching = false
    var pendingVoIPCallID: String?
    var voipToken = ""
    var apnsToken = ""
    var applyingCallKitEnd = false
    @Published var pendingAlanSettingsID: String?
    @Published var pendingAlanInviteID: String?
    @Published var alanKodiOn: [String: Bool] = [:]
    var pendingAlanKodiIntroIDs: Set<String> = []
    @Published var alanKodiWelcomes: [String: String] = [:]
    @Published var alanKodiLogs: [String: [AlanKodiLine]] = [:]
    @Published var alanKodiBans: [String: [String]] = [:]
    @Published var alanKodiMutes: [String: [String: Double]] = [:]
    @Published var alanKodiSaved: [String: [AlanKodiSavedItem]] = [:]
    /// In-memory only. Friend Spotify access tokens are never written to the vault.
    var friendSpotifyAccess: [String: (token: String, expiry: Double)] = [:]
    var alanKodiSavedDeletedIDs: [String] = []
    @Published var alanKodiPlay: [String: AlanKodiPlayState] = [:]
    var pendingAlanKodiNotices: [AlanKodiNotice] = []
    @Published var alanKodiComposerHint: String?
    @Published var pendingSettingsRoute: String?
    @Published var remoteScreenShare = false
    @Published var showAlanScreenViewer = false
    @Published var alanScreenTabOpen = false
    @Published var remoteCallJPEG: Data?
    @Published var callPathStatus = ""
    @Published var remoteWebRTCVideo = false
    @Published var cameraDenied = false
    @Published var micDenied = false
    @Published var callConnectedAt: Date?
    @Published var showGIFDrawer = false
    @Published var activeChatID: String?
    var pendingOpenChatID: String? {
        get { navigation.pendingOpenChatID }
        set {
            objectWillChange.send()
            navigation.pendingOpenChatID = newValue
            if newValue != nil { navigation.chatsHubSection = .messages }
        }
    }
    @Published var pendingFeedQuote: FeedQuoteWire?
    @Published var sparkCount = 0
    /// Exact Spark balance in fifths of a point (KODE World Sparks add 1 fifth = 0,2 each).
    @Published var sparkBalanceFifths = 0
    @Published var ownedSparkItems: Set<String> = SparkStoreCatalog.sanitizedOwnedItems(UserDefaults.standard.stringArray(forKey: "kode.ownedSparkItems") ?? []) {
        didSet {
            let clean = SparkStoreCatalog.sanitizedOwnedItems(ownedSparkItems)
            if clean != ownedSparkItems {
                ownedSparkItems = clean
                return
            }
            UserDefaults.standard.set(Array(ownedSparkItems).sorted(), forKey: "kode.ownedSparkItems")
        }
    }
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
            id: SparkStoreCatalog.lopAvatarItemID,
            title: SparkCharacterID.lop.displayName,
            detail: SparkCharacterID.lop.bundleDetail,
            price: SparkStoreCatalog.lopAvatarPrice
        ),
        SparkStoreItem(
            id: SparkStoreCatalog.minderAvatarItemID,
            title: SparkCharacterID.minder.displayName,
            detail: SparkCharacterID.minder.bundleDetail,
            price: SparkStoreCatalog.minderAvatarPrice
        ),
        SparkStoreItem(
            id: SparkStoreCatalog.sakalAvatarItemID,
            title: SparkCharacterID.sakal.displayName,
            detail: SparkCharacterID.sakal.bundleDetail,
            price: SparkStoreCatalog.sakalAvatarPrice
        ),
    ]
    var memberAvatarFiles: [String: String] = UserDefaults.standard.dictionary(forKey: "kode.memberAvatarFiles") as? [String: String] ?? [:]
    var memberAvatarPreset: [String: String] = UserDefaults.standard.dictionary(forKey: "kode.memberAvatarPreset") as? [String: String] ?? [:]
    var memberAvatarFrame: [String: String] = UserDefaults.standard.dictionary(forKey: "kode.memberAvatarFrame") as? [String: String] ?? [:]
    var memberAvatarPose: [String: Int] = UserDefaults.standard.dictionary(forKey: "kode.memberAvatarPose") as? [String: Int] ?? [:]
    var memberAvatarFace: [String: String] = UserDefaults.standard.dictionary(forKey: "kode.memberAvatarFace") as? [String: String] ?? [:]
    var lastMemberAvatarSignature: String?
    var outboxRetryAfter: [String: Date] = [:]
    var failedOutbox: [String: OutboxItem] = [:]
    @Published var sparkCollectTick = 0
    var pendingOpenGroupID: String? {
        get { navigation.pendingOpenGroupID }
        set {
            navigation.pendingOpenGroupID = newValue
            if newValue != nil { navigation.chatsHubSection = .messages }
            objectWillChange.send()
        }
    }
    var pendingOpenAlanID: String? {
        get { navigation.pendingOpenAlanID }
        set {
            navigation.pendingOpenAlanID = newValue
            if newValue != nil { navigation.showsAlanList = false }
            objectWillChange.send()
        }
    }
    @Published var pendingOpenRoomID: String?
    @Published var callMinimized = false
    @Published var chatLastRead: [String: Date] = [:]
    @Published var pinnedChatIDs: [String] = []
    @Published var keptMessageIDs: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "kode.keptMessages") ?? [])
    @Published var seenStoryIDs: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "kode.seenStories") ?? [])
    @Published var nudgeMutedChatIDs: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "kode.nudgeMutes") ?? [])
    @Published var pendingNudgeChatIDs: Set<String> = []
    @Published var nudgeBurst: NudgeBurstState?
    @Published var nudgeSentAt: [String: [Date]] = [:]
    @Published var mutedUntil: [String: Date] = [:]
    @Published var chatSearch = ""
    @Published var chatDrafts: [String: String] = [:]
    var deletedMessageTombstones: [String: Double] = [:]
    var plaintextSecretsMigrated = false
    var vaultStoredChatDrafts = false
    var vaultStoredAlanKodiSaved = false
    var vaultStoredAlanKodiLogs = false
    var vaultStoredAlanKodiSavedDeletedIDs = false
    @Published var feedLoading = false
    @Published var invite: InviteTicket?
    @Published var relayConnected = false
    @Published var relayGaveUp = false
    @Published var showsRelayBanner = false
    var relayBannerTask: Task<Void, Never>?
    @Published var nudgeShake = false
    @Published var nudgeShakeTrigger = 0
    @Published var toast: String?
    @Published var presentedAlanInviteID: String?
    @Published var reportTarget: String?
    var reportTargetID: String?
    @Published var showProblemReport = false
    @Published var activeCall: CallRecord?
    var conversationChromeIDs: Set<String> {
        get { navigation.conversationChromeIDs }
        set { navigation.conversationChromeIDs = newValue }
    }
    var hidesTabBar: Bool {
        KODEChromePolicy.hidesTabBar(
            selectedTab: selectedTab,
            conversationIDs: conversationChromeIDs,
            expandedMasa: showsExpandedAlanMasa
        )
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
    var backupDebounceTask: Task<Void, Never>?
    var backupRetryTask: Task<Void, Never>?
    var activeBackupTask: Task<Bool, Never>?
    var circleTombstones: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "kode.circleTombstones") ?? [])
    var backupSyncNeedsFollowUp = false
    var lastBackupUploadAt: Date = .distantPast
    var circleRecoveryNotified = false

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
    @Published var speakingLevels: [String: Double] = [:]
    @Published var pendingInvites: [PendingInvite] = []
    @Published var feedActivity: [FeedActivityItem] = []
    @Published var storyAudience: [String: StoryAudience] = [:]
    var unreadActivityCount: Int { feedActivity.filter { !$0.read && NotificationCopy.belongsInInbox(kind: $0.kind) }.count }

    let identity: IdentityStore
    let vault: SecureVault
    let haptics = HapticsAudio()
    let relay = RelayClient()
    var coverTransport: AlanCoverTransport?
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
    var outbox: [OutboxItem] = []
    var failedEnvelopeIDs: Set<String> = []
    var seenSharedCallIDs: Set<String> = []
    var failedEnvelopeOrder: [String] = []
    var decryptBannerSenders: Set<String> = []
    @Published var friendRepairIDs: Set<String> = []
    @Published var friendRepairVisibleIDs: Set<String> = []
    var lastFriendIntroAt: [String: Date] = [:]
    var friendshipKeysUpdatedIDs: Set<String> = []
    var lastPeerTrafficAt: [String: Date] = [:]
    var pendingHealBannerSenders: Set<String> = []
    var unknownInbound: [(mailbox: String, id: String, blob: Data)] = []
    @Published var identityRevealed = false
    var isAuthenticating = false
    var recentlyUnlockedUntil = Date.distantPast
    private var enteredBackground = false

    var sessions: [String: RatchetState] = [:]
    var demoPeer: LocalIdentity?
    var purgeTimer: Timer?
    var coverTimer: Timer?
    private var screenshotObserver: NSObjectProtocol?
    private var captureObserver: NSObjectProtocol?
    private var backgroundedAt: Date?
    var lastActivitySent: [String: Date] = [:]
    var typingExpiry: [String: Date] = [:]
    var callContactID: String?
    var callRoom = ""
    var callSecret = Data()
    var callKey = Data()
    var ringTimeout: Task<Void, Never>?
    var fallbackMachine = CallFallbackMachine()
    var fallbackTimer: Task<Void, Never>?
    var signalSeq: UInt32 = 0
    var callSession = CallSessionMachine()
    var pendingCallSignalBlobs: [Data] = []
    var webrtcReady = false
    var sdpRetransmitTask: Task<Void, Never>?
    var mailboxSignalRetry: Task<Void, Never>?
    var webrtcRemoteTrack: RTCVideoTrack?
    var webrtcLocalTrack: RTCVideoTrack?
    var relayMediaStarted = false
    var usingSFU = false
    var sfuRecovering = false
    var sfuRecoverAttempts = 0
    var usingFrameVoice = false
    var frameVoiceSession = ""
    var frameVoiceRosterTask: Task<Void, Never>?
    var mediaEpoch: UInt32 = 1
    @Published var sfuRoster: SFURosterSnapshot?
    let cryptoQueue = DispatchQueue(label: "app.kode.crypto", qos: .userInitiated)
    var cryptoTail: Task<Void, Never>?
    private let persistQueue = DispatchQueue(label: "app.kode.persist", qos: .utility)
    private var persistWork: DispatchWorkItem?
    private var draftPersistTask: Task<Void, Never>?
    var persistScheduleCount = 0
    private var persistEpoch = 0
    private var lastWrittenEpoch = 0
    /// Test hook: epochs actually written, oldest first.
    var persistWriteEpochs: [Int] = []
    private var presenceTimer: Timer?
    private var heartbeatTimer: Timer?
    private var lastUserActivity = Date()
    var appIsActive = true

    var palette: KODEPalette { KODEPalette.make(theme: KODETheme.shared.kind, accentHex: settings.accentHex) }
    var kodeID: String { identity.kodeID }
    var language: AppLanguage { AppLanguage(rawValue: settings.language) ?? .system }
    var layoutDirection: LayoutDirection { language.isRTL ? .rightToLeft : .leftToRight }

    func t(_ key: String) -> String {
        L10n.t(key, language: language)
    }

    private var navigationSink: AnyCancellable?

    init() {
        Hardening.applyProcessWide()
        InstallBootstrap.run()
        IdentitySchemaMigration.run()
        identity = IdentityStore()
        RelayAuth.configure(privateKey: identity.identity.signingPrivate)
        vault = SecureVault()
        navigationSink = navigation.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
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
                    self.endCall(localOnly: false, missed: false, reason: "callkit-end", path: "callsBridge.onEnd")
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
        migratePowerSavingPreference()
        migrateDiscordLikeDefaults()
        retireDecoyPIN()
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshLowPowerMode() }
        }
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
        resetLegacyAlternateIconIfNeeded()
        KODETheme.shared.apply(settings.theme)
        applyInterfaceStyle()
        if onboarded && !profile.setupComplete && !profile.displayName.isEmpty {
            profile.setupComplete = true
        }
        if vault.storeUnreadable {
            toast = "Yerel kayıt açılamadı. Sohbetler silinmedi."
        } else if vault.storeFilePresent && vault.load() == nil {
            toast = "Yerel kayıt açılamadı. Sohbetler silinmedi."
        } else {
            persist()
        }
        nowPlayingManager.start()
        startPresenceLifecycle()
        loadChatPrefs()
        loadFailedEnvelopeIDs()
        if onboarded { noteUserActivity() }
        installUITestSeedIfNeeded()
        ensureProfileIdentity()
        NotificationCenter.default.addObserver(forName: Notification.Name("kode.accountGone"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.signOutIfAccountGone() }
        }
        if onboarded {
            Task { @MainActor [weak self] in await self?.confirmAccountStillExists() }
        }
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

    static let liveRelayURL = RelayConfig.baseURL

    func restore() {
        guard let snap = vault.load() else {
            if !vault.storeFilePresent {
                if let legacy = UserDefaults.standard.dictionary(forKey: "kode.drafts") as? [String: String], !legacy.isEmpty {
                    chatDrafts = legacy
                }
                loadAlanKodiSaved()
                loadAlanKodiLogs()
            }
            return
        }
        contacts = snap.contacts
        let savedNames = UserDefaults.standard.dictionary(forKey: "kode.contactUsernames") as? [String: String] ?? [:]
        let hiddenNames = Set(UserDefaults.standard.stringArray(forKey: "kode.hiddenUsernames") ?? [])
        for idx in contacts.indices {
            contacts[idx].username = savedNames[contacts[idx].id] ?? contacts[idx].username
            contacts[idx].hideUsername = hiddenNames.contains(contacts[idx].id)
        }
        deletedMessageTombstones = VaultBackupGuard.liveMessageTombstones(snap.deletedMessageTombstones)
        plaintextSecretsMigrated = snap.plaintextSecretsMigrated
        vaultStoredChatDrafts = snap.chatDraftsStored
        vaultStoredAlanKodiSaved = snap.alanKodiSavedStored
        vaultStoredAlanKodiLogs = snap.alanKodiLogsStored
        vaultStoredAlanKodiSavedDeletedIDs = snap.alanKodiSavedDeletedIDsStored
        chatDrafts = snap.chatDrafts
        if !plaintextSecretsMigrated, !snap.chatDraftsStored, chatDrafts.isEmpty,
           let legacy = UserDefaults.standard.dictionary(forKey: "kode.drafts") as? [String: String], !legacy.isEmpty {
            chatDrafts = legacy
        }
        alanKodiSavedDeletedIDs = snap.alanKodiSavedDeletedIDs
        messages = snap.messages.map { message in
            var copy = message
            copy.expiresAt = MessageExpiry.clamped(
                createdAt: message.createdAt,
                expiresAt: message.expiresAt,
                sharedThread: ConversationRetentionPolicy.isSharedThread(message.contactID)
            )
            return hydrateMediaMessage(copy)
        }.filter { deletedMessageTombstones[$0.id] == nil }
        calls = snap.calls
        profile = snap.profile
        restoreSahneFirstOpenOwned()
        retireWithdrawnSparkAvatar()
        retireGeceAvatar()
        settings = snap.settings
        settings.relayURL = Self.liveRelayURL
        settings.demoMode = false
        KODETheme.shared.apply(settings.theme)
        migratePowerSavingPreference()
        migrateDiscordLikeDefaults()
        retireDecoyPIN()
        sessions = snap.sessions
        outbox = snap.outbox
        onboarded = snap.onboarded
        restoreSocial(snap)
        if snap.alanKodiSavedStored || !snap.alanKodiSaved.isEmpty { alanKodiSaved = snap.alanKodiSaved }
        if snap.alanKodiLogsStored || !snap.alanKodiLogs.isEmpty { alanKodiLogs = snap.alanKodiLogs }
        loadAlanKodiSaved()
        loadAlanKodiLogs()
        migratePlaintextSecretsIfNeeded()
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
            if ProfileFace.hasAvatar(preset: card.avatarStyle) || !ProfileFace.hasAvatar(preset: contacts[idx].avatarPreset) {
                contacts[idx].avatarPreset = card.avatarStyle
            }
            contacts[idx].inboxToken = card.inboxToken
            contacts[idx].isInitiator = initiator
            var incoming = card.sharedProfile
            if incoming.avatarStyle == "anonim", ProfileFace.hasAvatar(preset: contacts[idx].avatarPreset) {
                incoming.avatarStyle = contacts[idx].avatarPreset
                incoming.avatarFrame = contacts[idx].avatarFrame
                incoming.avatarPose = contacts[idx].avatarPose
                incoming.profileCoverStyle = contacts[idx].profileCoverStyle
                incoming.profileCoverEnabled = contacts[idx].profileCoverEnabled
                incoming.callWallpaperStyle = contacts[idx].callWallpaperStyle
                incoming.callWallpaperEnabled = contacts[idx].callWallpaperEnabled
            }
            applySharedProfile(incoming, at: idx)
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

    func migratePlaintextSecretsIfNeeded() {
        guard !vault.storeUnreadable else { return }
        if vault.storeFilePresent {
            guard let existing = vault.load() else { return }
            if chatDrafts.isEmpty && !existing.chatDrafts.isEmpty { return }
            if alanKodiSaved.isEmpty && !existing.alanKodiSaved.isEmpty { return }
            if alanKodiLogs.isEmpty && !existing.alanKodiLogs.isEmpty { return }
            if alanKodiSavedDeletedIDs.isEmpty && !existing.alanKodiSavedDeletedIDs.isEmpty { return }
        }
        if plaintextSecretsMigrated {
            if vault.load()?.plaintextSecretsMigrated == true {
                UserDefaults.standard.removeObject(forKey: "kode.drafts")
                UserDefaults.standard.removeObject(forKey: "kode.alanKodi.saved.\(kodeID)")
                UserDefaults.standard.removeObject(forKey: "kode.alanKodi.savedDeleted.\(kodeID)")
                UserDefaults.standard.removeObject(forKey: "kode.alanKodi.logs.\(kodeID)")
            }
            return
        }
        plaintextSecretsMigrated = true
        persist()
        flushPersist()
        guard let verified = vault.load(), verified.plaintextSecretsMigrated else {
            plaintextSecretsMigrated = false
            return
        }
        vaultStoredChatDrafts = true
        vaultStoredAlanKodiSaved = true
        vaultStoredAlanKodiLogs = true
        vaultStoredAlanKodiSavedDeletedIDs = true
        if verified.chatDrafts == chatDrafts {
            UserDefaults.standard.removeObject(forKey: "kode.drafts")
        }
        if verified.alanKodiSaved == alanKodiSaved {
            UserDefaults.standard.removeObject(forKey: "kode.alanKodi.saved.\(kodeID)")
        }
        if verified.alanKodiSavedDeletedIDs == alanKodiSavedDeletedIDs {
            UserDefaults.standard.removeObject(forKey: "kode.alanKodi.savedDeleted.\(kodeID)")
        }
        if verified.alanKodiLogs == alanKodiLogs {
            UserDefaults.standard.removeObject(forKey: "kode.alanKodi.logs.\(kodeID)")
        }
    }

    func scheduleDraftPersist() {
        draftPersistTask?.cancel()
        draftPersistTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled, let self else { return }
            self.draftPersistTask = nil
            self.persist()
            self.flushPersist(sync: false)
        }
    }

    func flushDraftPersist(sync: Bool = false) {
        draftPersistTask?.cancel()
        draftPersistTask = nil
        persist()
        flushPersist(sync: sync)
    }

    /// Birim testleri uygulamayı aynı süreçte açar. Konak model kasayı yazmaz; testin kendi modeli yazar.
    /// Release derlemesinde kapatılamaz.
    #if DEBUG
    var vaultWritesEnabled = true

    func disableVaultWritesForUnitTests() {
        vaultWritesEnabled = false
        persistWork?.cancel()
        persistWork = nil
        draftPersistTask?.cancel()
        draftPersistTask = nil
    }
    #endif

    private var vaultWritesAllowed: Bool {
        #if DEBUG
        vaultWritesEnabled
        #else
        true
        #endif
    }

    func persist() {
        persistScheduleCount += 1
        guard vaultWritesAllowed, !vault.storeUnreadable else { return }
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
            feedItemKeys: feedItemKeys,
            chatDrafts: chatDrafts,
            alanKodiSaved: alanKodiSaved,
            alanKodiLogs: alanKodiLogs,
            deletedMessageTombstones: VaultBackupGuard.liveMessageTombstones(deletedMessageTombstones),
            alanKodiSavedDeletedIDs: alanKodiSavedDeletedIDs,
            plaintextSecretsMigrated: plaintextSecretsMigrated
        )
        persistWork?.cancel()
        persistEpoch += 1
        let epoch = persistEpoch
        let names = KodeDictionary.fromPairs(contacts.map { ($0.id, $0.username) })
        let hidden = contacts.filter(\.hideUsername).map(\.id)
        let work = DispatchWorkItem { [weak self, vault] in
            self?.writeSnapshot(snapshot, epoch: epoch, names: names, hidden: hidden)
        }
        persistWork = work
        persistQueue.asyncAfter(deadline: .now() + 0.28, execute: work)
        if onboarded && backupRestoreCompleted {
            scheduleBackupSync(immediate: false)
        }
    }

    func flushPersist(sync: Bool = true) {
        persistWork?.cancel()
        persistWork = nil
        guard vaultWritesAllowed, !vault.storeUnreadable else { return }
        persistEpoch += 1
        let epoch = persistEpoch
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
            feedItemKeys: feedItemKeys,
            chatDrafts: chatDrafts,
            alanKodiSaved: alanKodiSaved,
            alanKodiLogs: alanKodiLogs,
            deletedMessageTombstones: VaultBackupGuard.liveMessageTombstones(deletedMessageTombstones),
            alanKodiSavedDeletedIDs: alanKodiSavedDeletedIDs,
            plaintextSecretsMigrated: plaintextSecretsMigrated
        )
        let names = KodeDictionary.fromPairs(contacts.map { ($0.id, $0.username) })
        let hidden = contacts.filter(\.hideUsername).map(\.id)
        let write = { [weak self, vault] in
            guard let self else { return }
            self.writeSnapshot(snapshot, epoch: epoch, names: names, hidden: hidden)
        }
        if sync {
            persistQueue.sync(execute: write)
        } else {
            persistQueue.async(execute: write)
        }
    }

    private func writeSnapshot(_ snapshot: SecureVault.Snapshot, epoch: Int, names: [String: String], hidden: [String]) {
        guard vaultWritesAllowed, epoch >= lastWrittenEpoch else { return }
        vault.save(snapshot)
        lastWrittenEpoch = epoch
        persistWriteEpochs.append(epoch)
        UserDefaults.standard.set(names, forKey: "kode.contactUsernames")
        UserDefaults.standard.set(hidden, forKey: "kode.hiddenUsernames")
    }

    var lastProfileBroadcast = Date.distantPast
    var lastBroadcastPresence: PresenceStatus?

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

    func memberActivity(for member: GroupMember) -> String {
        if member.id == kodeID { return profile.presence.pillLabel }
        if let contact = contacts.first(where: { $0.id == member.id }) {
            if let track = contact.nowPlaying, !contact.aboutHidden, !SpotifyBrand.isSpotify(track) { return track.line }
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

    var speakingTask: Task<Void, Never>?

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
                CallDiagnosticLog.shared.record("app-background", detail: self.activeCall == nil ? "idle" : "in-call")
                self.enteredBackground = true
                self.appIsActive = false
                self.heartbeatTimer?.invalidate()
                self.backgroundedAt = Date()
                self.refreshPresenceLifecycle()
                self.flushDraftPersist(sync: true)
                if self.callScreenOn { ScreenShareIPC.beatHeartbeat() }
                self.syncBackupInBackground()
                self.nowPlayingManager.flushBeforeSuspend()
                if self.settings.hideAppSwitcher { self.switcherShield = true }
            }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                CallDiagnosticLog.shared.record("app-foreground", detail: self.activeCall == nil ? "idle" : "in-call")
                self.switcherShield = false
                self.appIsActive = true
                self.startHeartbeat()
                self.noteUserActivity()
                self.purgeExpired()
                self.relay.ensureConnected()
                self.relay.keepWarm()
                Task { @MainActor in
                    _ = await self.pullNewerCloudBackup()
                    self.syncCirclesFromServer()
                }
                self.watchSocialMailboxes()
                self.flushOutbox()
                self.retryFailedSends()
                self.broadcastProfile(force: true)
                self.nowPlayingManager.refreshSoon()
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

    /// Local fixture for the chat transition UI test. DEBUG only, launch argument only.
    func installUITestSeedIfNeeded() {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-KODEUITestSeed") else { return }
        onboarded = true
        locked = false
        profile.displayName = "Denetim"
        profile.setupComplete = true
        settings.theme = .paper
        KODETheme.shared.apply(.paper)
        let now = Date()
        let expiry = now.addingTimeInterval(60 * 60 * 20)
        var seededContacts: [Contact] = []
        var seededMessages: [ChatMessage] = []
        for index in 0..<8 {
            let id = String(format: "KODE-UI-%04d", index)
            var contact = Contact(
                id: id,
                displayName: "Kişi \(index)",
                statusText: "",
                agreementPub: Data(repeating: UInt8(index + 1), count: 32),
                signingPub: Data(repeating: UInt8(index + 2), count: 32),
                verified: true,
                blockedUnknown: false,
                isDemo: true
            )
            contact.friendship = "friends"
            seededContacts.append(contact)
            let count = index == 0 ? 80 : 8
            for messageIndex in 0..<count {
                seededMessages.append(ChatMessage(
                    id: "\(id)-\(messageIndex)",
                    contactID: id,
                    kind: .text,
                    text: "Denetim iletisi \(messageIndex)",
                    audioFile: nil,
                    mediaFile: nil,
                    outgoing: messageIndex % 2 == 0,
                    createdAt: now.addingTimeInterval(Double(messageIndex - count)),
                    expiresAt: expiry,
                    status: .read,
                    replyTo: nil,
                    reaction: nil,
                    listened: true,
                    collapsed: false
                ))
            }
        }
        ownedSparkItems.insert(SparkStoreCatalog.mistikAvatarItemID)
        if let mistik = MistikSticker.all.first {
            seededMessages.append(ChatMessage(
                id: "KODE-UI-0000-sticker",
                contactID: "KODE-UI-0000",
                kind: .text,
                text: KODEStickerWire.encode(SparkSticker(mistik: mistik)),
                audioFile: nil,
                mediaFile: nil,
                outgoing: false,
                createdAt: now.addingTimeInterval(1),
                expiresAt: expiry,
                status: .read,
                replyTo: nil,
                reaction: nil,
                listened: true,
                collapsed: false
            ))
        }
        contacts = seededContacts
        let group = KodeGroup(
            id: "group-ui-0",
            name: "Grup 0",
            key: Data(repeating: 9, count: 32),
            members: [GroupMember(id: kodeID, role: .admin, displayName: "Ben")],
            createdAt: now
        )
        groups = [group]
        for messageIndex in 0..<12 {
            seededMessages.append(ChatMessage(
                id: "group-ui-0-\(messageIndex)",
                contactID: "g:group-ui-0",
                kind: .text,
                text: "Grup iletisi \(messageIndex)",
                audioFile: nil,
                mediaFile: nil,
                outgoing: messageIndex % 2 == 0,
                createdAt: now.addingTimeInterval(Double(messageIndex - 12)),
                expiresAt: expiry,
                status: .read,
                replyTo: nil,
                reaction: nil,
                listened: true,
                collapsed: false
            ))
        }
        let alan = KodeAlan(
            id: "alan-ui-0",
            name: "Alan 0",
            key: Data(repeating: 7, count: 32),
            inviteCode: "UITEST",
            members: [GroupMember(id: kodeID, role: .admin, displayName: "Ben")],
            rooms: [KodeAlanRoom(id: "room-0", name: "Sohbet"), KodeAlanRoom(id: "voice-0", name: "Masa", kind: "voice")],
            createdAt: now
        )
        alanlar = [alan]
        showsAlanList = true
        messages = seededMessages
        persist()
        flushPersist()
        #endif
    }
}
