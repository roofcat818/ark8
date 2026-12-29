import SwiftUI

/// One open-source notice. Entries come from every `*.licenses.json` file in the bundled
/// `Licenses` folder, so new notices can be added by dropping files there.
struct OSSNotice: Decodable, Identifiable, Equatable {
    var name: String
    var license: String
    var version: String?
    var files: [String]
    var note: String? = nil

    var id: String { name }

    static func load(bundle: Bundle = .main) -> [OSSNotice] {
        let folder = bundle.urls(forResourcesWithExtension: "json", subdirectory: "Licenses") ?? []
        let manifests = (folder.isEmpty ? (bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []) : folder)
            .filter { $0.lastPathComponent.hasSuffix(".licenses.json") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        var seen = Set<String>()
        return manifests
            .flatMap { url -> [OSSNotice] in
                guard let data = try? Data(contentsOf: url) else { return [] }
                return (try? JSONDecoder().decode([OSSNotice].self, from: data)) ?? []
            }
            .filter { seen.insert($0.name).inserted }
    }

    func text(bundle: Bundle = .main) -> String {
        files.compactMap { file -> String? in
            let ns = file as NSString
            let base = ns.deletingPathExtension
            let ext = ns.pathExtension
            guard let url = bundle.url(forResource: base, withExtension: ext, subdirectory: "Licenses")
                    ?? bundle.url(forResource: base, withExtension: ext) else { return nil }
            return try? String(contentsOf: url, encoding: .utf8)
        }
        .joined(separator: "\n\n────────\n\n")
    }
}

struct OSSLicensesCard: View {
    @EnvironmentObject var model: AppModel
    private let notices = OSSNotice.load()

    var body: some View {
        KODEGroupedCard(title: "Lisanslar") {
            ForEach(Array(notices.enumerated()), id: \.element.id) { index, notice in
                if index > 0 { KODEHairline() }
                NavigationLink {
                    OSSNoticeView(notice: notice)
                } label: {
                    HStack(spacing: 8) {
                        Text(notice.name)
                            .foregroundStyle(model.palette.text)
                            .multilineTextAlignment(.leading)
                        Spacer()
                        Text(notice.license)
                            .font(.caption)
                            .foregroundStyle(model.palette.secondary)
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(model.palette.secondary)
                    }
                    .padding(14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct OSSNoticeView: View {
    @EnvironmentObject var model: AppModel
    let notice: OSSNotice

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text([notice.license, notice.version ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(KODEType.caption.weight(.semibold))
                    .foregroundStyle(model.palette.accent)
                if let note = notice.note, !note.isEmpty {
                    Text(note)
                        .font(KODEType.caption)
                        .foregroundStyle(model.palette.secondary)
                }
                Text(notice.text())
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(model.palette.text)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
        }
        .background(model.palette.background.ignoresSafeArea())
        .navigationTitle(notice.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
