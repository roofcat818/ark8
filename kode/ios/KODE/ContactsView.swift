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
                        detail: "QR kodu okutun veya buluşma parolasıyla arkadaş ekleyin."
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
                }
            }
            .scrollContentBackground(.hidden)
            .background(model.palette.background)
            .navigationTitle(model.t("tab.contacts"))
            .kodeHeaderChrome()
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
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
                        TextField(model.t("contacts.add"), text: $manualCode)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                        Button(model.t("invite.generate")) {
                            model.addContactFromInvite(manualCode)
                            showManual = false
                        }
                    }
                    .navigationTitle(model.t("contacts.add"))
                }
            }
    }
}

struct QRScannerSheet: View {
    var onCode: (String) -> Void
    @StateObject private var holder = ScannerHolder()

    var body: some View {
        ZStack {
            CameraPreview(session: holder.controller.session)
                .ignoresSafeArea()
            VStack {
                Text("QR kodu çerçeveye alın")
                    .padding(8)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
                    .padding(.top, 24)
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
