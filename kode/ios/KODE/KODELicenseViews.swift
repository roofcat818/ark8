import SwiftUI

struct KODELicense: Identifiable {
    let id: String
    let title: String
    let kind: String
    let note: String

    static let all: [KODELicense] = [
        KODELicense(id: "fluent-emoji-MIT", title: "Fluent Emoji", kind: "MIT",
                    note: "KODE Emoji çizimlerinin çoğu Microsoft Fluent Emoji temel alınarak yeniden tasarlandı."),
        KODELicense(id: "noto-emoji-Apache-2.0", title: "Noto Emoji", kind: "Apache 2.0",
                    note: "Bazı KODE Emoji çizimleri Google Noto Emoji temel alınarak yeniden tasarlandı."),
        KODELicense(id: "noto-region-flags", title: "Bayraklar", kind: "Kamu malı",
                    note: "Ülke bayrakları Noto Emoji region-flags koleksiyonundan uyarlandı."),
    ]

    var text: String {
        guard let url = Bundle.main.resourceURL?
            .appendingPathComponent("KODEEmoji/Licenses", isDirectory: true)
            .appendingPathComponent(id + ".txt"),
              let body = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return body
    }
}

struct KODELicenseView: View {
    @EnvironmentObject var model: AppModel
    let license: KODELicense

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(license.note)
                    .font(KODEType.caption)
                    .foregroundStyle(model.palette.secondary)
                Text(license.text)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(model.palette.text)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle(license.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
