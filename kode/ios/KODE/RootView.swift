import SwiftUI
import KODECore

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            model.palette.background.ignoresSafeArea()
            if !model.onboarded {
                OnboardingView()
                    .transition(.opacity)
            } else if model.locked {
                LockScreenView()
                    .transition(.opacity)
            } else {
                MainTabView()
                    .transition(.opacity)
            }

            if model.onboarded, !model.locked, model.showWelcomeSparkReward {
                WelcomeSparkRewardView()
                    .zIndex(80)
                    .transition(.opacity)
            }

            if model.dissolving {
                model.palette.background
                    .ignoresSafeArea()
                    .opacity(0.92)
                    .transition(.opacity)
            }

            if model.switcherShield {
                KODEPrivacyShieldView()
                    .zIndex(90)
            }

            if let incoming = model.incomingCall {
                IncomingCallView(call: incoming)
            }

            if KODEFeatureFlags.screenSharingEnabled && model.callScreenOn {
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

            if model.onboarded, !model.relayConnected, !model.settings.demoMode {
                VStack {
                    Button {
                        model.relay.ensureConnected()
                    } label: {
                        Text(model.relayGaveUp ? "Bağlantı yok · Yeniden dene" : "Bağlanıyor…")
                    }
                    .buttonStyle(KODEPillButtonStyle(role: .secondary))
                    .padding(.top, 54)
                    Spacer()
                }
            }


            if let banner = model.incomingBanner, model.activeChatID != banner.contactID {
                VStack {
                    IncomingBannerView(banner: banner)
                        .padding(.top, model.callMinimized ? 86 : 54)
                    Spacer()
                }
            }

            if let card = model.miniPlayer {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        MiniPlayerOverlay(card: card)
                    }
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

            if let burst = model.nudgeBurst, burst.spark {
                NudgeBurstOverlay(burst: burst)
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
                        .padding(.bottom, model.hidesTabBar ? 28 : 88)
                }
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        model.toast = nil
                    }
                }
            }
        }
        .tint(model.palette.accent)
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
        .overlay {
            if let call = model.activeCall, !model.callMinimized, !model.isAlanHangout {
                if call.contactID.hasPrefix("g:")
                    || model.callCameraOn
                    || model.remoteWebRTCVideo
                    || model.remoteCallJPEG != nil
                    || model.remoteScreenShare {
                    VoiceCallView(call: call)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                } else {
                    FloatingCallCard(
                        call: call,
                        mode: .active,
                        quiet: model.settings.reduceMotion || model.powerModeEnabled
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            }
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

    var body: some View {
        NavigationStack {
            Form {
                Text(subject).foregroundStyle(model.palette.secondary)
                TextField("Ne oldu?", text: $note, axis: .vertical)
                    .lineLimit(4...8)
            }
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    KCloseButton()
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gönder") {
                        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        model.toast = "Bildirim alındı"
                        dismiss()
                    }
                    .disabled(note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
        .buttonStyle(KODEPressButtonStyle())
    }
}

struct NudgeShakeModifier: ViewModifier {
    let trigger: Int
    @State private var phase: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .offset(x: sin(phase * .pi * 16) * 28 * (1 - phase))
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
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    private var quiet: Bool { systemReduceMotion || model.settings.reduceMotion }

    var body: some View {
        TimelineView(.animation(minimumInterval: quiet ? 60 : 1.0 / 20.0, paused: quiet)) { context in
            let t = quiet ? 0.0 : context.date.timeIntervalSinceReferenceDate
            let breathe = quiet ? 1.0 : (1.0 + 0.032 * sin(t * 1.15))
            let ringAngle = quiet ? 18.0 : t * 11.0
            let glowOpacity = quiet ? 0.24 : (0.20 + 0.07 * sin(t * 1.05))

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let glow = quiet ? 0.18 : (0.16 + 0.05 * sin(t * 1.05))

                ZStack {
                    Color(hex: "07080C")
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(hex: "2DD4BF").opacity(glow), Color.clear],
                                center: .center,
                                startRadius: 12,
                                endRadius: max(w, h) * 0.38
                            )
                        )
                        .frame(width: w * 0.92, height: w * 0.92)
                    VStack(spacing: 16) {
                        KODELogo(size: 72)
                            .scaleEffect(quiet ? 1 : breathe)
                        Text("KODE")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .tracking(5)
                            .foregroundStyle(Color(hex: "F3F4F6"))
                        HStack(spacing: 6) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Uçtan uca şifreli")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(Color(hex: "2DD4BF"))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color(hex: "101218"))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color(hex: "242938"), lineWidth: 1))
                    }
                }
                .frame(width: w, height: h)
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("KODE gizlilik ekranı")
    }
}
