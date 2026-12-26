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
                        Text("KODE")
                            .font(.system(size: 28, weight: .semibold, design: .rounded))
                            .foregroundStyle(model.palette.accent)
                    )
            }

            if model.nudgeShake {
                Color.clear
                    .modifier(ShakeEffect(animating: model.nudgeShake))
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
        .tint(model.palette.accent)
        .animation(KODEMotion.snap, value: model.onboarded)
        .animation(KODEMotion.snap, value: model.locked)
        .animation(KODEMotion.dissolve, value: model.dissolving)
        .animation(KODEMotion.crisp, value: model.nudgeShake)
        .fullScreenCover(item: Binding(
            get: { model.activeCall },
            set: { model.activeCall = $0 }
        )) { call in
            VoiceCallView(call: call)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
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
