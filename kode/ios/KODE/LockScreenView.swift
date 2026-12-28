import SwiftUI

struct LockScreenView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            Color(hex: "07080C").ignoresSafeArea()
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(hex: "2DD4BF").opacity(0.22), Color.clear],
                        center: .center,
                        startRadius: 8,
                        endRadius: 160
                    )
                )
                .frame(width: 280, height: 280)
            VStack(spacing: 18) {
                Spacer()
                KODELogo(size: 72)
                Text("KODE")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .tracking(4)
                    .foregroundStyle(Color(hex: "F3F4F6"))
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.caption.weight(.semibold))
                    Text("Uçtan uca şifreli")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(Color(hex: "2DD4BF"))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color(hex: "101218"))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color(hex: "242938"), lineWidth: 1))
                Text(model.t("lock.title"))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color(hex: "F3F4F6"))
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
                        .background(Color(hex: "101218"))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "242938"), lineWidth: 1))
                        .padding(.horizontal, 48)
                        .onChange(of: model.pinEntry) { _, value in
                            if value.count >= 4 { model.evaluatePIN(value) }
                        }
                }
                Spacer()
            }
        }
        .onAppear {
            if model.settings.biometricLock { model.unlockBiometric() }
        }
    }
}
