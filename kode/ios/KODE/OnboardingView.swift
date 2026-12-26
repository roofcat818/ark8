import SwiftUI
import PhotosUI

struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("KODE")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(model.palette.accent)
                Text(model.t("onboard.tagline"))
                    .foregroundStyle(model.palette.secondary)

                ProfileAvatarView(size: 88)
                HStack(spacing: 12) {
                    ForEach(AvatarPreset.allCases) { preset in
                        Button {
                            model.profile.avatarPreset = preset
                            model.profile.avatarSymbol = preset.symbol
                        } label: {
                            VStack(spacing: 6) {
                                KODEMascotAvatar(
                                    style: KODEAvatarStyle.from(preset: preset),
                                    size: 54,
                                    accent: model.palette.accent
                                )
                                Text(preset.turkishLabel).font(.caption2)
                            }
                            .padding(8)
                            .background(model.profile.avatarPreset == preset ? model.palette.accent.opacity(0.25) : model.palette.elevated)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack {
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Text(model.t("profile.pick"))
                    }
                    Button(model.t("profile.camera")) { showCamera = true }
                }

                TextField("Görünen Ad", text: $model.profile.displayName)
                    .padding(12)
                    .background(model.palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                Picker("Durum", selection: $model.profile.presence) {
                    ForEach(PresenceStatus.switcherCases, id: \.self) { status in
                        Text(status.turkishLabel).tag(status)
                    }
                }
                .pickerStyle(.segmented)

                TextField("Kısa durum notu", text: $model.profile.bio)
                    .padding(12)
                    .background(model.palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                Button(model.t("onboard.enter")) {
                    model.completeOnboarding()
                }
                .buttonStyle(KODEPrimaryButton())
            }
            .padding(24)
        }
        .foregroundStyle(model.palette.text)
        .onChange(of: pickerItem) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self) {
                    model.setProfilePhoto(data)
                }
            }
        }
        .sheet(isPresented: $showCamera) {
            CameraPicker { data in model.setProfilePhoto(data) }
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
