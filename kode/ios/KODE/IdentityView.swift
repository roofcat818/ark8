import SwiftUI
import KODECore

struct IdentityView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    ProfileAvatarView(size: 96)
                    if let image = QRRenderer.image(from: model.sessionInvitePayload) {
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 220, height: 220)
                            .padding(16)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                    }
                    Text(model.maskedKodeID)
                        .font(.system(.title2, design: .monospaced).weight(.semibold))
                        .onTapGesture { model.identityRevealed.toggle() }
                    Text(model.sessionInviteCode)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(model.palette.secondary)
                    Button("Davet kodunu yenile") { model.rotateSessionInvite() }
                        .font(.caption)
                    Text(model.profile.displayName)
                        .foregroundStyle(model.palette.secondary)
                    Text(model.profile.presence.turkishLabel)
                        .font(.footnote)
                        .foregroundStyle(model.palette.secondary)

                    Button(model.t("identity.invite")) {
                        model.createInvite()
                    }
                    .buttonStyle(KODEPrimaryButton())

                    if let invite = model.invite {
                        VStack(spacing: 6) {
                            Text(invite.code)
                                .font(.system(.title3, design: .monospaced))
                            Text(model.t("identity.once"))
                                .font(.caption)
                                .foregroundStyle(model.palette.secondary)
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(model.palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                }
                .padding(24)
            }
            .background(model.palette.background)
            .foregroundStyle(model.palette.text)
            .navigationTitle(model.t("tab.identity"))
        }
    }
}
