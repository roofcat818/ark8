import SwiftUI
import AVFoundation

struct ContactsView: View {
    @EnvironmentObject var model: AppModel
    @State private var showScanner = false
    @State private var showManual = false
    @State private var manualCode = ""

    var body: some View {
            List {
                if model.contacts.isEmpty {
                    KODEEmptyState(
                        icon: "person.badge.plus",
                        title: "Henüz kişi yok",
                        detail: "QR kodu okutun veya davet koduyla arkadaş ekleyin.",
                        actionTitle: "Davet kodu",
                        action: { showManual = true }
                    )
                    .listRowBackground(Color.clear)
                }
                ForEach(model.contacts) { contact in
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
                        Button("Sil", role: .destructive) {
                            model.removeContact(contact)
                        }
                    }
                    .contextMenu {
                        Button("Mesaj") { model.pendingOpenChatID = contact.id; model.selectedTab = 0 }
                        Button("Ara") { model.startCall(with: contact) }
                        Button("Profili gör") { model.pendingOpenChatID = contact.id; model.selectedTab = 0 }
                        Button(contact.hideUsername ? "Kullanıcı adını göster" : "Kullanıcı adını gizle") {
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
                    Form {
                        if let image = QRRenderer.image(from: model.sessionInvitePayload.isEmpty ? model.qrPayload : model.sessionInvitePayload) {
                            Image(uiImage: image)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 180, height: 180)
                                .frame(maxWidth: .infinity)
                        }
                        Text("Karşı taraf bu buluşma QR kodunu tarasın.")
                            .onAppear {
                                if model.sessionInviteCode.isEmpty { model.startMeetCode() }
                            }
                            .font(.footnote)
                            .foregroundStyle(model.palette.secondary)
                        TextField("@kullanıcı", text: $manualCode)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Kullanıcı adıyla ekle") {
                            Task { await model.addFriend(username: manualCode) }
                            showManual = false
                        }
                        TextField(model.t("contacts.add"), text: $manualCode)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                        Button(model.t("invite.generate")) {
                            model.addContactFromInvite(manualCode)
                            showManual = false
                        }
                        Button("QR tara") {
                            showManual = false
                            showScanner = true
                        }
                    }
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
