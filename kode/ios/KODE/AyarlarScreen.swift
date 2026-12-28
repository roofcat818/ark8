import SwiftUI
import KODECore

struct AyarlarScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var settingsTab = 0
    @State private var confirmDestroy = false
    @State private var confirmSignOut = false
    @State private var showGuide = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Ayarlar")
                        .font(.system(size: 26, weight: .heavy))
                        .foregroundStyle(Color(hex: "F3F4F6"))
                    KODEInlineSettingsPanel(
                        settingsTab: $settingsTab,
                        onDestroy: { confirmDestroy = true },
                        onGuide: { showGuide = true },
                        onSignOut: { confirmSignOut = true }
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 96)
            }
            .background(Color(hex: "07080C"))
            .kodeTabRoot()
            .sheet(isPresented: $showGuide) { HowKODEWorksView { showGuide = false } }
            .sheet(isPresented: $confirmDestroy) { DestroyAccountSheet() }
            .confirmationDialog("Çıkış yap", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Çıkış yap", role: .destructive) { Task { _ = await model.signOut() } }
                Button("Vazgeç", role: .cancel) {}
            }
        }
    }
}
