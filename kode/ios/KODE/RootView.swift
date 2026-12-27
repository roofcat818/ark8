import SwiftUI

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
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .ignoresSafeArea()
                    .overlay(
                        KODELogo(size: 56)
                    )
            }

            if let incoming = model.incomingCall {
                VStack(spacing: 16) {
                    Text(model.t("call.incoming")).font(.headline)
                    Text(incoming.contactName).font(.title2.weight(.semibold))
                    HStack(spacing: 24) {
                        Button(model.t("call.decline")) { model.declineIncomingCall() }
                            .foregroundStyle(model.palette.danger)
                        Button(model.t("call.answer")) { model.answerIncomingCall() }
                            .foregroundStyle(model.palette.accent)
                    }
                }
                .padding(24)
                .background(model.palette.elevated)
                .clipShape(RoundedRectangle(cornerRadius: 20))
            }

            if model.onboarded, !model.relayConnected, !model.settings.demoMode {
                VStack {
                    Button {
                        model.relay.ensureConnected()
                    } label: {
                        Text(model.relayGaveUp ? "Bağlantı yok · Yeniden dene" : "Bağlanıyor…")
                            .font(KODEType.caption.weight(.semibold))
                            .foregroundStyle(model.palette.text)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(model.palette.elevated)
                            .clipShape(Capsule())
                    }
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

            if let effect = model.emojiFX {
                EmojiFXOverlay(effect: effect, trigger: model.emojiFXTrigger)
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                            if model.emojiFXTrigger > 0 { model.emojiFX = nil }
                        }
                    }
            }

            if let notice = model.decryptNotice, model.selectedTab != 2 {
                VStack {
                    Button {
                        model.dismissDecryptNotice()
                    } label: {
                        HStack {
                            Text(notice)
                            Image(systemName: "xmark")
                        }
                        .font(.footnote)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(model.palette.elevated)
                        .clipShape(Capsule())
                    }
                    .padding(.top, 54)
                    Spacer()
                }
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
                        .padding(.bottom, 28)
                }
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        model.toast = nil
                    }
                }
            }
        }
        .modifier(NudgeShakeModifier(trigger: model.nudgeShakeTrigger))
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
            VoiceCallView(call: call)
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
            .offset(
                x: sin(phase * .pi * 10) * 18 * (1 - phase),
                y: cos(phase * .pi * 8) * 12 * (1 - phase)
            )
            .onChange(of: trigger) { _, _ in
                phase = 0
                withAnimation(.easeOut(duration: 1.2)) { phase = 1 }
            }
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
