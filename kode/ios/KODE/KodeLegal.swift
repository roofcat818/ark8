import SwiftUI
import SafariServices
import KODECore

/// Legal pages hosted by the link worker (kode/link-worker/src/legal.ts).
enum KodeLegalPage: String, CaseIterable, Identifiable {
    case privacy = "/gizlilik"
    case kvkk = "/kvkk"
    case terms = "/kosullar"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .privacy: return "Gizlilik Politikası"
        case .kvkk: return "KVKK Aydınlatma Metni"
        case .terms: return "Kullanım Koşulları"
        }
    }

    var url: URL { URL(string: KodeLinkConfig.KODE_LINK_BASE + rawValue)! }

    static func isLegalURL(_ url: URL) -> Bool {
        guard url.host?.lowercased() == URL(string: KodeLinkConfig.KODE_LINK_BASE)?.host?.lowercased() else { return false }
        let path = url.path.lowercased()
        return allCases.contains { $0.rawValue == path } || path.hasPrefix("/en/")
    }
}

enum KodeLegal {
    // TODO: placeholder. Keep in sync with LEGAL_CONTACT_EMAIL in kode/link-worker/src/legal.ts.
    static let contactEmail = "iletisim@kode.app"
    static let termsVersion = 1
    static let termsKey = "kode.termsAcceptedVersion"

    static var termsAccepted: Bool { UserDefaults.standard.integer(forKey: termsKey) >= termsVersion }
    static func acceptTerms() { UserDefaults.standard.set(termsVersion, forKey: termsKey) }

    static func mailURL(subject: String, body: String) -> URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = contactEmail
        parts.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        return parts.url
    }
}

struct KodeSafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.preferredControlTintColor = UIColor(Koz.ember)
        return controller
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

extension View {
    func kodeLegalSheet(_ page: Binding<KodeLegalPage?>) -> some View {
        sheet(item: page) { item in
            KodeSafariView(url: item.url).ignoresSafeArea()
        }
    }
}

/// "Devam ederek ..." line on the sign-in / registration screen.
struct KodeLegalConsentLine: View {
    @EnvironmentObject var model: AppModel
    @State private var page: KodeLegalPage?

    var body: some View {
        VStack(spacing: 6) {
            Text("Devam ederek Kullanım Koşulları'nı kabul eder, Gizlilik Politikası ve KVKK Aydınlatma Metni'ni okuduğunu onaylarsın.")
                .font(.caption)
                .foregroundStyle(model.palette.secondary)
                .multilineTextAlignment(.center)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { links }
                VStack(spacing: 6) { links }
            }
        }
        .kodeLegalSheet($page)
    }

    @ViewBuilder private var links: some View {
        link(.terms, "Kullanım Koşulları")
        link(.privacy, "Gizlilik")
        link(.kvkk, "KVKK")
    }

    private func link(_ target: KodeLegalPage, _ label: String) -> some View {
        Button(label) { page = target }
            .font(.caption.weight(.semibold))
            .foregroundStyle(model.palette.accent)
            .buttonStyle(.plain)
    }
}

/// Legal links card on Ayarlar > Hakkında.
struct KodeLegalSettingsCard: View {
    @EnvironmentObject var model: AppModel
    @State private var page: KodeLegalPage?

    var body: some View {
        KODEGroupedCard(title: "Yasal") {
            ForEach(KodeLegalPage.allCases) { item in
                Button { page = item } label: {
                    HStack {
                        Text(item.title).foregroundStyle(model.palette.text)
                        Spacer()
                        Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(model.palette.secondary)
                    }
                    .padding(14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                KODEHairline()
            }
            Button {
                if let url = KodeLegal.mailURL(subject: "KODE", body: "") { UIApplication.shared.open(url) }
            } label: {
                HStack {
                    Text("İletişim").foregroundStyle(model.palette.text)
                    Spacer()
                    Text(KodeLegal.contactEmail).foregroundStyle(model.palette.secondary)
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .kodeLegalSheet($page)
    }
}

/// One-time acceptance of the terms before posting to the feed or stories.
struct KodeTermsGate<Content: View>: View {
    @EnvironmentObject var model: AppModel
    @ViewBuilder var content: () -> Content
    @State private var accepted = KodeLegal.termsAccepted
    @State private var page: KodeLegalPage?

    var body: some View {
        if accepted {
            content()
        } else {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Paylaşmadan önce")
                            .font(KODEType.title)
                            .foregroundStyle(model.palette.text)
                        Text("KODE'de uygunsuz içeriğe ve kötüye kullanan kullanıcılara sıfır tolerans uygulanır. Taciz, şiddet, nefret söylemi ve spam yasaktır. Şikayet edilen içerik incelenir, kuralları ihlal eden hesaplar kapatılır.")
                            .font(KODEType.body)
                            .foregroundStyle(model.palette.secondary)
                        Button("Kullanım Koşulları'nı oku") { page = .terms }
                            .font(KODEType.headline)
                            .foregroundStyle(model.palette.accent)
                            .buttonStyle(.plain)
                        Button("Kabul ediyorum") {
                            KodeLegal.acceptTerms()
                            accepted = true
                        }
                        .buttonStyle(KODEPrimaryButtonStyle())
                    }
                    .padding(24)
                }
                .background(model.palette.background.ignoresSafeArea())
                .toolbar { ToolbarItem(placement: .topBarTrailing) { KCloseButton() } }
            }
            .kodeLegalSheet($page)
        }
    }
}
