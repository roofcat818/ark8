import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @State private var page = 0

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("KODE")
                .font(.system(size: 42, weight: .bold, design: .rounded))
                .foregroundStyle(model.palette.accent)
            Text(model.t("onboard.tagline"))
                .foregroundStyle(model.palette.secondary)

            if page == 0 {
                VStack(alignment: .leading, spacing: 12) {
                    bullet("Cihazında Curve25519 / Ed25519 kimlik üretilir")
                    bullet("Özel anahtarlar yalnızca Keychain’de durur")
                    bullet("Kimlik kodun: \(model.kodeID)")
                }
                .padding()
                .background(model.palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: 18))
            } else {
                VStack(spacing: 12) {
                    if let image = QRRenderer.image(from: model.qrPayload) {
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 180, height: 180)
                            .padding(12)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    Text(model.kodeID)
                        .font(.system(.title3, design: .monospaced))
                    Text(model.t("onboard.share"))
                        .font(.footnote)
                        .foregroundStyle(model.palette.secondary)
                }
            }

            Spacer()
            Button(page == 0 ? model.t("onboard.create") : model.t("onboard.enter")) {
                if page == 0 { page = 1 } else { model.completeOnboarding() }
            }
            .buttonStyle(KODEPrimaryButton())
            .padding(.bottom, 24)
        }
        .padding(24)
        .foregroundStyle(model.palette.text)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(model.palette.accent).frame(width: 6, height: 6).padding(.top, 6)
            Text(text)
        }
    }
}

struct KODEPrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color.accentColor.opacity(configuration.isPressed ? 0.75 : 1))
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
