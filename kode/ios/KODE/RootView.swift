import SwiftUI
import UIKit
import AVFoundation
import Photos
import UserNotifications
import KODECore

enum KODEPermissionPrompt {
    static func requestUndetermined() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                guard granted else { return }
                DispatchQueue.main.async {
                    UIApplication.shared.registerForRemoteNotifications()
                }
            }
        }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        }
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .video) { _ in }
        }
        if PHPhotoLibrary.authorizationStatus(for: .readWrite) == .notDetermined {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { _ in }
        }
    }
}

/// Bağlantı bandı. Sohbette yazı alanının üstünde durur, üstüne binmez.
struct RelayConnectionBanner: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if model.onboarded, model.showsRelayBanner, !model.relayConnected, !model.settings.demoMode {
            Button {
                model.relay.ensureConnected()
            } label: {
                Text(model.relayGaveUp ? "Bağlantı yok · Yeniden dene" : "Bağlanıyor…")
            }
            .buttonStyle(KODEPillButtonStyle(role: .secondary))
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("relay.banner")
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var theme: KODETheme

    private var debugScreenshotScreen: Bool {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        return args.contains("-KODEStoryInviteCardPreview")
            || args.contains("-KODEStoryInviteCardPreviewCover")
            || args.contains("-KODEStoryInvitePublishedDemo")
            || args.contains("-KODEAlanStoryShareDemo")
            || args.contains("-KODEIntegrationTusFrames")
            || args.contains("-KODEIntegrationTusCloseup")
            || args.contains("-KODEIntegrationFrames")
            || args.contains("-KODEIntegrationCoverCombos")
            || args.contains("-KODEIntegrationStickers")
            || args.contains("-KODEKagitStage1Preview")
        #else
        return false
        #endif
    }

    @ViewBuilder
    private var debugScreenshotContent: some View {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-KODEStoryInviteCardPreview") || args.contains("-KODEStoryInviteCardPreviewCover") {
            KozStoryInvitePreviewScreen(withCover: args.contains("-KODEStoryInviteCardPreviewCover"))
        } else if args.contains("-KODEStoryInvitePublishedDemo") {
            KozStoryInvitePublishedDemoScreen()
        } else if args.contains("-KODEAlanStoryShareDemo") {
            KozAlanStoryShareDemoScreen()
        } else if args.contains("-KODEIntegrationTusFrames") {
            KaptanFrameScreenshotScreen()
                .onAppear { model.ensureIntegrationScreenshotDemo() }
        } else if args.contains("-KODEIntegrationTusCloseup") {
            KaptanSleeveCloseupScreen()
                .onAppear { model.ensureIntegrationScreenshotDemo() }
        } else if args.contains("-KODEIntegrationFrames") {
            SparkFrameScreenshotScreen()
                .onAppear { model.ensureIntegrationScreenshotDemo() }
        } else if args.contains("-KODEIntegrationCoverCombos") {
            SparkCoverComboScreenshotScreen()
                .onAppear { model.ensureIntegrationScreenshotDemo() }
        } else if args.contains("-KODEKagitStage1Preview") {
            KagitKapilarPreview()
        } else {
            SparkStickerPickerDrawer(onSparkSticker: { _ in }, onMistikSticker: { _ in })
                .onAppear { model.ensureIntegrationScreenshotDemo() }
        }
        #else
        EmptyView()
        #endif
    }

    var body: some View {
        let _ = theme.kind
        ZStack {
            KagitBackdrop()
            if debugScreenshotScreen {
                debugScreenshotContent
            } else if !model.onboarded {
                OnboardingView()
                    .transition(.opacity)
            } else if model.locked {
                LockScreenView()
                    .transition(.opacity)
            } else {
                MainTabView()
                    .transition(.opacity)
            }

            if model.signingOut {
                ZStack {
                    KozTransitionBackdrop(quiet: model.pausesAmbientMotion)
                    KozBrandLockup(quiet: model.pausesAmbientMotion, caption: "Güvenle çıkış yapılıyor…")
                }
                .ignoresSafeArea()
                .transition(.opacity)
            }

            if model.dissolving {
                ZStack {
                    KozTransitionBackdrop(quiet: model.pausesAmbientMotion)
                    KozBrandLockup(quiet: model.pausesAmbientMotion, caption: "Bir saniye…")
                }
                .ignoresSafeArea()
                .transition(.opacity)
            }

            if model.switcherShield {
                KODEPrivacyShieldView()
                    .zIndex(90)
            }

            if let incoming = model.incomingCall {
                IncomingCallView(call: incoming)
            }

            if KODEFeatureFlags.screenSharingEnabled && model.callScreenOn && !model.isAlanHangout {
                VStack {
                    HStack {
                        Spacer()
                        ScreenShareStopPill()
                    }
                    .padding(.top, 54)
                    .padding(.trailing, 16)
                    Spacer()
                }
            }

            if !model.hidesTabBar {
                VStack {
                    RelayConnectionBanner()
                        .padding(.top, 54)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .allowsHitTesting(true)
            }


            if let banner = model.incomingBanner, model.activeChatID != banner.contactID {
                VStack {
                    IncomingBannerView(banner: banner)
                        .padding(.top, model.callMinimized ? 86 : 54)
                    Spacer()
                }
            }

            if model.sparkCollectTick > 0 {
                SparkCollectOverlay(trigger: model.sparkCollectTick)
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) {
                            if model.sparkCollectTick > 0 { model.sparkCollectTick = 0 }
                        }
                    }
            }

            if let burst = model.nudgeBurst {
                ZStack {
                    if burst.spark {
                        NudgeBurstOverlay(burst: burst)
                    }
                    LightningStormOverlay(burst: burst, calmParticles: model.pausesAmbientMotion)
                }
                .allowsHitTesting(false)
                .ignoresSafeArea()
            }

            if let toast = model.toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.footnote)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(model.palette.elevated)
                        .clipShape(Capsule())
                        .padding(.bottom, model.hidesTabBar ? 28 : KODEChromeMetrics.tabBarClearance)
                }
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        model.toast = nil
                    }
                }
            }
        }
        .kodeObservedTheme()
        .tint(model.palette.accent)
        .onAppear { if model.onboarded { KODEPermissionPrompt.requestUndetermined() } }
        .onChange(of: model.onboarded) { _, ready in
            if ready { KODEPermissionPrompt.requestUndetermined() }
        }
        .animation(KODEMotion.snap, value: model.onboarded)
        .animation(KODEMotion.snap, value: model.locked)
        .animation(KODEMotion.dissolve, value: model.dissolving)
        .animation(KODEMotion.crisp, value: model.nudgeShake)
        .sheet(isPresented: Binding(
            get: { model.reportTarget != nil },
            set: { if !$0 { model.reportTarget = nil } }
        )) {
            ReportSheet(title: "Bildir", subject: model.reportTarget ?? "")
        }
        .sheet(isPresented: $model.showProblemReport) {
            ReportSheet(title: "Sorun bildir", subject: "Uygulama")
        }
        .alert("Mikrofon izni gerekli", isPresented: $model.micDenied) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text("KODE şifreli arama için mikrofon izni gerekli. Ayarlar’dan mikrofonu açabilirsiniz.")
        }
        .fullScreenCover(isPresented: $model.showAlanScreenViewer) {
            ScreenShareViewer(peerName: model.remoteScreenSharerName) {
                model.showAlanScreenViewer = false
            }
            .environmentObject(model)
        }
        .fullScreenCover(item: Binding(
            get: { (model.callMinimized || model.isAlanHangout) ? nil : model.activeCall },
            set: { newValue in
                if newValue == nil, model.activeCall != nil {
                    model.callMinimized = true
                }
            }
        )) { call in
            KozCallHost(call: call)
            .toolbar(.hidden, for: .tabBar)
            .transition(.opacity.combined(with: .scale(scale: 0.98)))
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct ReportSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let title: String
    let subject: String
    @State private var note = ""
    @State private var reason = "diger"
    @State private var sending = false

    private var contact: Contact? {
        guard model.reportTarget != nil, let id = model.reportTargetID else { return nil }
        return model.contacts.first { $0.id == id }
    }

    var body: some View {
        NavigationStack {
            Form {
                Text(subject).foregroundStyle(model.palette.secondary)
                if contact != nil {
                    Picker("Neden", selection: $reason) {
                        ForEach(WorldStories.reasons, id: \.self) { item in
                            Text(WorldStories.turkishReason(item)).tag(item)
                        }
                    }
                    .pickerStyle(.inline)
                    Text("Mesajların şifreli olduğu için şikayete mesaj içeriği eklenmez.")
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                } else {
                    TextField("Ne oldu?", text: $note, axis: .vertical)
                        .lineLimit(4...8)
                    Text("Gönder'e dokununca \(KodeLegal.contactEmail) adresine bir e-posta taslağı açılır.")
                        .font(.caption)
                        .foregroundStyle(model.palette.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(KozBackdrop())
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    KCloseButton()
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gönder") { send() }
                        .disabled(sending || (contact == nil && note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                }
            }
        }
        .presentationDetents([contact == nil ? .medium : .large])
        .buttonStyle(KODEPressButtonStyle())
    }

    private func send() {
        if let contact {
            sending = true
            Task {
                let ok = await model.reportUser(contact, reason: reason)
                sending = false
                if ok { dismiss() }
            }
            return
        }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = KodeLegal.mailURL(subject: "KODE: \(title)", body: trimmed) else { return }
        UIApplication.shared.open(url) { opened in
            if opened { dismiss() } else { model.toast = "E-posta uygulaması açılamadı" }
        }
    }
}

struct NudgeShakeModifier: ViewModifier {
    let trigger: Int
    @State private var phase: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .offset(x: phase >= 1 ? 0 : sin(phase * .pi * 16) * 28 * (1 - phase))
            .onChange(of: trigger) { _, _ in start() }
    }

    private func start() {
        phase = 0
        withAnimation(.easeOut(duration: 1.0)) { phase = 1 }
    }
}

struct ShakeEffect: GeometryEffect {
    var animating: Bool
    var amount: CGFloat = 10
    var shakes: CGFloat = 4
    var animatableData: CGFloat {
        get { animating ? 1 : 0 }
        set { }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let translation = amount * sin(animatableData * .pi * shakes)
        return ProjectionTransform(CGAffineTransform(translationX: translation, y: 0))
    }
}

/// Fully opaque, edge-to-edge privacy shield for the iOS app switcher.
/// Looks clean immediately on iOS's static snapshot and breathes gently when active.
struct KODEPrivacyShieldView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            KozTransitionBackdrop(quiet: model.pausesAmbientMotion)
            KozBrandLockup(quiet: model.pausesAmbientMotion)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("KODE gizlilik ekranı")
    }
}
