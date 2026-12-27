import SwiftUI
import AVFoundation

struct ContactsView: View {
    @EnvironmentObject var model: AppModel
    @State private var showScanner = false
    @State private var showManual = false
    @State private var manualCode = ""

    var body: some View {
            List {
                ForEach(model.contacts.filter { $0.friendship == "pendingIn" }) { contact in
                    HStack {
                        Text(contact.shownName)
                        Spacer()
                        Button("Kabul") { model.acceptFriend(contact) }
                        Button("Reddet", role: .destructive) { model.declineFriend(contact) }
                    }
                    .listRowBackground(model.palette.surface)
                }
                if model.contacts.filter({ $0.friendship == "friends" }).isEmpty {
                    KODEEmptyState(
                        icon: "person.badge.plus",
                        title: "Henüz kişi yok",
                        detail: "KODE ADI ile ara, bağlantıyı aç veya QR tara.",
                        actionTitle: "Arkadaş ekle",
                        action: { showManual = true }
                    )
                    .listRowBackground(Color.clear)
                }
                ForEach(model.contacts.filter { $0.friendship == "friends" }) { contact in
                    NavigationLink {
                        ChatScreen(contact: contact)
                    } label: {
                        HStack(spacing: 12) {
                            ContactAvatarView(contact: contact, size: 40, isAnimated: false, showsOnlineDot: true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(contact.shownName)
                                Text(contact.aboutHidden || contact.bio.isEmpty ? " " : contact.bio)
                                    .font(.caption)
                                    .foregroundStyle(model.palette.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .listRowBackground(model.palette.surface)
                    .swipeActions {
                        Button("Arkadaşlıktan çıkar", role: .destructive) {
                            model.removeContact(contact)
                        }
                    }
                    .contextMenu {
                        Button("Mesaj") { model.pendingOpenChatID = contact.id; model.selectedTab = 0 }
                        Button("Ara") { model.startCall(with: contact) }
                        Button("Profili gör") { model.pendingOpenChatID = contact.id; model.selectedTab = 0 }
                        Button(contact.hideUsername ? "KODE ADI’nı göster" : "KODE ADI’nı gizle") {
                            model.setHideUsername(contact, !contact.hideUsername)
                        }
                        Button(contact.blocked ? "Engeli kaldır" : "Engelle", role: .destructive) {
                            model.setBlocked(contact, !contact.blocked)
                        }
                        Button("Bildir") { model.reportTarget = contact.shownName }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .navigationTitle("Kişiler")
            .navigationBarTitleDisplayMode(.large)
            .kodeScrollChrome()
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showScanner = true } label: { Image(systemName: "qrcode.viewfinder") }
                        .foregroundStyle(model.palette.accent)
                    Button { showManual = true } label: { Image(systemName: "plus") }
                        .foregroundStyle(model.palette.accent)
                }
            }
            .sheet(isPresented: $showScanner) {
                QRScannerSheet { code in
                    model.addContactFromQR(code)
                    showScanner = false
                }
            }
            .sheet(isPresented: $showManual) {
                NavigationStack {
                    ScrollView {
                        VStack(spacing: 16) {
                            KimligimCard()
                            TextField("KODE ADI ile ara", text: $manualCode)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(12)
                                .background(model.palette.elevated)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            Button("Arkadaş ekle") {
                                Task { await model.addFriend(username: manualCode) }
                                showManual = false
                            }
                            .buttonStyle(KODEPrimaryButtonStyle())
                        }
                        .padding(16)
                    }
                    .background(model.palette.background)
                    .navigationTitle("Arkadaş ekle")
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { showManual = false } } }
                }
            }
    }
}

struct QRScannerSheet: View {
    var onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var holder = ScannerHolder()

    var body: some View {
        ZStack {
            CameraPreview(session: holder.controller.session)
                .ignoresSafeArea()
            VStack {
                HStack {
                    Button("Kapat") { dismiss() }
                        .font(.headline)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.black.opacity(0.55))
                        .clipShape(Capsule())
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                Text("QR kodu çerçeveye alın")
                    .padding(8)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
                    .padding(.top, 12)
                Spacer()
            }
        }
        .onAppear {
            holder.controller.onCode = onCode
            holder.controller.configure()
            holder.controller.start()
        }
        .onDisappear { holder.controller.stop() }
    }
}

final class ScannerHolder: ObservableObject {
    let controller = QRScannerController()
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }
    func updateUIView(_ uiView: PreviewView, context: Context) {}
}

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}
