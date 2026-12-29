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
            .background(model.palette.background)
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

                ZStack {
                    // 100% opaque midnight-slate backdrop — zero underlying content bleed
                    LinearGradient(
                        colors: [
                            Color(hex: "080C15"),
                            Color(hex: "0E1626"),
                            Color(hex: "121C30"),
                            Color(hex: "090E18")
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    // Soft, restful twilight ambient halos (indigo/violet + warm rose-gold, not green-heavy)
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(hex: "6366F1").opacity(glowOpacity), Color.clear],
                                center: .center,
                                startRadius: 10,
                                endRadius: max(w, h) * 0.42
                            )
                        )
                        .frame(width: w * 0.9, height: w * 0.9)
                        .offset(x: -w * 0.24, y: -h * 0.22)

                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(hex: "EC4899").opacity(glowOpacity * 0.72), Color.clear],
                                center: .center,
                                startRadius: 10,
                                endRadius: max(w, h) * 0.36
                            )
                        )
                        .frame(width: w * 0.78, height: w * 0.78)
                        .offset(x: w * 0.28, y: h * 0.24)

                    // Subtle drifting micro-sparks
                    ForEach(0..<4, id: \.self) { idx in
                        let offsets: [(CGFloat, CGFloat)] = [(-0.24, -0.11), (0.26, -0.08), (-0.20, 0.13), (0.22, 0.11)]
                        let driftY = quiet ? 0 : CGFloat(sin(t * 1.1 + Double(idx) * 1.6) * 5.0)
                        let twinkle = quiet ? 0.55 : (0.35 + 0.40 * (0.5 + 0.5 * sin(t * 1.5 + Double(idx) * 1.3)))
                        let tint: Color = idx == 0 ? KODESparkPalette.gold : (idx == 1 ? KODESparkPalette.cyan : (idx == 2 ? KODESparkPalette.pink : KODESparkPalette.violet))
                        SparkEmblemShape(pinch: 0.18)
                            .fill(tint)
                            .frame(width: idx.isMultiple(of: 2) ? 8 : 6, height: idx.isMultiple(of: 2) ? 8 : 6)
                            .position(x: w * (0.5 + offsets[idx].0), y: h * (0.5 + offsets[idx].1) + driftY)
                            .opacity(twinkle)
                    }

                    // Centerpiece: KODE emblem + gentle orbital ring + clean wordmark
                    VStack(spacing: 18) {
                        ZStack {
                            Circle()
                                .fill(
                                    RadialGradient(
                                        colors: [
                                            Color(hex: "38BDF8").opacity(glowOpacity * 0.85),
                                            Color(hex: "A855F7").opacity(glowOpacity * 0.45),
                                            Color.clear
                                        ],
                                        center: .center,
                                        startRadius: 16,
                                        endRadius: 82
                                    )
                                )
                                .frame(width: 164, height: 164)
                                .scaleEffect(breathe)

                            Circle()
                                .strokeBorder(
                                    AngularGradient(
                                        colors: [
                                            Color(hex: "38BDF8").opacity(0.42),
                                            Color(hex: "A855F7").opacity(0.32),
                                            Color(hex: "EC4899").opacity(0.28),
                                            Color(hex: "F5B544").opacity(0.32),
                                            Color(hex: "38BDF8").opacity(0.42)
                                        ],
                                        center: .center,
                                        angle: .degrees(ringAngle)
                                    ),
                                    lineWidth: 1.25
                                )
                                .frame(width: 108, height: 108)

                            Circle()
                                .fill(Color(hex: "111827").opacity(0.92))
                                .frame(width: 92, height: 92)
                                .overlay(
                                    Circle().stroke(Color.white.opacity(0.08), lineWidth: 1)
                                )

                            KODELogo(size: 56)
                                .scaleEffect(breathe)
                        }

                        VStack(spacing: 6) {
                            Text("KODE")
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                                .tracking(5)
                                .foregroundStyle(Color(hex: "F5EDE1"))
                            HStack(spacing: 5) {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Color(hex: "A9AFC8"))
                                Text("Uçtan uca şifreli")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Color(hex: "A9AFC8"))
                            }
                        }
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
