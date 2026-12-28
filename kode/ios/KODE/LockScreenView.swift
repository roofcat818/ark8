import SwiftUI

struct LockScreenView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            KODELogo(size: 64)
            Image(systemName: "lock.fill")
                .font(.system(size: 36))
                .foregroundStyle(model.palette.accent)
            Text(model.t("lock.title"))
                .font(.title2.weight(.semibold))
            if model.settings.biometricLock {
                Button(model.t("lock.bio")) {
                    model.unlockBiometric()
                }
                .buttonStyle(KODEPrimaryButton())
                .padding(.horizontal, 32)
            }
            if model.settings.pinLock {
                SecureField(model.t("lock.pin"), text: $model.pinEntry)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .padding()
                    .background(model.palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 48)
                    .onChange(of: model.pinEntry) { _, value in
                        if value.count >= 4 { model.evaluatePIN(value) }
                    }
            }
            Spacer()
        }
        .foregroundStyle(model.palette.text)
        .onAppear {
            if model.settings.biometricLock { model.unlockBiometric() }
        }
    }
}
