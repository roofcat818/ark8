import SwiftUI

struct LockScreenView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            KozTransitionBackdrop(quiet: model.settings.reduceMotion)
            VStack(spacing: 18) {
                Spacer()
                KozBrandLockup(quiet: model.settings.reduceMotion, logoSize: 84)
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Koz.apricot)
                    Text(model.t("lock.title"))
                        .font(KozFont.heading(20))
                        .foregroundStyle(Koz.paper)
                }
                .padding(.top, 18)
                if model.settings.biometricLock {
                    KozButton(title: model.t("lock.bio"), icon: "faceid", expand: true) {
                        model.unlockBiometric()
                    }
                    .padding(.horizontal, 40)
                }
                if model.settings.pinLock {
                    SecureField(model.t("lock.pin"), text: $model.pinEntry)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .font(KozFont.mono(18, weight: .semibold))
                        .foregroundStyle(Koz.paper)
                        .padding(14)
                        .kozCard(radius: 16, folded: true, stroke: Koz.ember.opacity(0.45))
                        .padding(.horizontal, 56)
                        .onChange(of: model.pinEntry) { _, value in
                            if value.count >= 4 { model.evaluatePIN(value) }
                        }
                }
                Spacer()
            }
        }
        .environment(\.colorScheme, .dark)
        .onAppear {
            if model.settings.biometricLock { model.unlockBiometric() }
        }
    }
}
