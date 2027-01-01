import SwiftUI
import KODECore

/// Köz tokens for Alan Kodi room chrome. Gathered here so the redesign can switch them in one place.
enum AlanKodiRoomChrome {
    static var paper: Color { Kagit.ink }
    static var muted: Color { Kagit.muted }
    static var dim: Color { Kagit.muted }
    static var apricot: Color { Kagit.clay }
    static var ember: Color { Kagit.clay }
    static var surface: Color { Kagit.sheet }
    static var line: Color { Kagit.line }
    static var ink: Color { Kagit.paper }
    static let side: CGFloat = 20
    static let tap: CGFloat = 44
}

/// Command list height from the space actually left above the composer.
enum AlanKodiCommandListLayout {
    static let rowHeight: CGFloat = 44
    static let maxRows: CGFloat = 4
    static let minRows: CGFloat = 3
    /// Two short Alan bubbles, so the chat stays readable above the list.
    static let messageReserve: CGFloat = 96
    static let composerReserve: CGFloat = 64
    static let compactTableReserve: CGFloat = 72

    static func keyboardHeight(for screen: CGSize) -> CGFloat {
        if screen.width >= 768 { return 398 }
        if screen.height <= 667 { return 260 }
        if screen.height <= 852 { return 336 }
        return 346
    }

    static func listHeight(available: CGFloat, table: CGFloat, composer: CGFloat = composerReserve) -> CGFloat {
        let left = available - table - composer - messageReserve
        let cap = rowHeight * maxRows
        guard left > 0 else { return 0 }
        return min(cap, left)
    }

    static func messagesRemainVisible(available: CGFloat, table: CGFloat, list: CGFloat, composer: CGFloat = composerReserve) -> Bool {
        available - table - list - composer >= messageReserve - 0.5
    }
}

private struct AlanKodiCommandListKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var alanKodiCommandListOpen: Bool {
        get { self[AlanKodiCommandListKey.self] }
        set { self[AlanKodiCommandListKey.self] = newValue }
    }
}

extension AlanKodiRoomChrome {
    static var cardFill: LinearGradient {
        LinearGradient(
            colors: [apricot.opacity(0.13), ember.opacity(0.05), Koz.spark.opacity(0.06)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var stripe: LinearGradient {
        LinearGradient(colors: [apricot, ember], startPoint: .top, endPoint: .bottom)
    }
}

struct AlanKodiRoomCard: View {
    let text: String
    let time: String
    var welcome: Bool = false
    var privateOnly: Bool = false
    var mention: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                KodeBotAvatar(size: 28)
                Text(AlanKodi.botName)
                    .font(KozFont.body(13.5, weight: .bold, relativeTo: .caption))
                    .foregroundStyle(AlanKodiRoomChrome.paper)
                Text(AlanKodi.botLabel)
                    .font(KozFont.mono(9, weight: .semibold))
                    .foregroundStyle(AlanKodiRoomChrome.apricot)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(AlanKodiRoomChrome.ember.opacity(0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                Spacer(minLength: 8)
                Text(time)
                    .font(KozFont.mono(10.5))
                    .foregroundStyle(AlanKodiRoomChrome.dim)
            }
            if welcome {
                welcomeBody
            } else {
                Text(text)
                    .font(KozFont.body(15.5))
                    .foregroundStyle(AlanKodiRoomChrome.paper)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if privateOnly {
                Text(AlanKodi.privateMark)
                    .font(KozFont.body(12, weight: .medium, relativeTo: .caption))
                    .foregroundStyle(AlanKodiRoomChrome.muted)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AlanKodiRoomChrome.cardFill)
        .clipShape(Koz.fold(20, sharp: 6))
        .overlay(alignment: .leading) {
            AlanKodiRoomChrome.stripe
                .frame(width: 3)
                .padding(.vertical, 14)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(AlanKodi.botName), bot. \(text)")
    }

    @ViewBuilder
    private var welcomeBody: some View {
        let lines = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                welcomeTitle(lines.first ?? text)
                if lines.count > 1 {
                    Text(lines[1])
                        .font(KozFont.body(13.5))
                        .foregroundStyle(AlanKodiRoomChrome.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            Image("MinderSticker_01-selam")
                .resizable()
                .scaledToFit()
                .frame(height: 88)
                .accessibilityHidden(true)
        }
    }

    private func welcomeTitle(_ raw: String) -> Text {
        if let mention, let range = raw.range(of: mention) {
            let before = String(raw[..<range.lowerBound])
            let after = String(raw[range.upperBound...])
            return Text(before)
                .font(KozFont.heading(19))
                .foregroundStyle(AlanKodiRoomChrome.paper)
            + Text(mention)
                .font(KozFont.heading(19))
                .foregroundStyle(AlanKodiRoomChrome.apricot)
            + Text(after)
                .font(KozFont.heading(19))
                .foregroundStyle(AlanKodiRoomChrome.paper)
        }
        return Text(raw)
            .font(KozFont.heading(19))
            .foregroundStyle(AlanKodiRoomChrome.paper)
    }
}

struct AlanKodiComposerAccessory: View {
    @EnvironmentObject var model: AppModel
    let alan: KodeAlan
    let draft: String
    var maxHeight: CGFloat = AlanKodiCommandListLayout.rowHeight * AlanKodiCommandListLayout.maxRows
    var onPick: (String) -> Void

    var body: some View {
        let access = model.alanKodiAccess(alan)
        let items = AlanKodi.suggestions(draft: draft, access: access).filter { KODELevelDisplay.showsAlanCommand($0.names[0]) }
        let slash = AlanKodi.looksLikeSlash(draft)
        if model.canRunAlanKodi(alan), slash, maxHeight >= AlanKodiCommandListLayout.rowHeight {
            VStack(alignment: .leading, spacing: 0) {
                if let hint = model.alanKodiComposerHint {
                    Text(hint)
                        .font(KozFont.body(13, weight: .medium, relativeTo: .caption))
                        .foregroundStyle(AlanKodiRoomChrome.muted)
                        .padding(.horizontal, AlanKodiRoomChrome.side)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else if items.isEmpty {
                    Text(AlanKodi.unknownHint)
                        .font(KozFont.body(13, weight: .medium, relativeTo: .caption))
                        .foregroundStyle(AlanKodiRoomChrome.muted)
                        .padding(.horizontal, AlanKodiRoomChrome.side)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.element.usage) { index, spec in
                                Button {
                                    onPick(spec.argument == .none ? spec.usage : spec.usage.replacingOccurrences(of: " <metin>", with: " ").replacingOccurrences(of: " <ad>", with: " ").replacingOccurrences(of: " <ad> <süre>", with: " ").replacingOccurrences(of: " <ödül>", with: " ").replacingOccurrences(of: " <süre> <başlık>", with: " ").replacingOccurrences(of: " <no>", with: " ").replacingOccurrences(of: " <tetik>", with: " ").replacingOccurrences(of: " <ad veya kimlik>", with: " "))
                                } label: {
                                    HStack(spacing: 12) {
                                        Text(spec.usage)
                                            .font(KozFont.mono(12.5, weight: .semibold))
                                            .foregroundStyle(AlanKodiRoomChrome.paper)
                                        Text(spec.summary)
                                            .font(KozFont.body(13.5))
                                            .foregroundStyle(AlanKodiRoomChrome.muted)
                                            .lineLimit(1)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, AlanKodiRoomChrome.side)
                                    .frame(minHeight: AlanKodiRoomChrome.tap)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if index < items.count - 1 {
                                    Rectangle()
                                        .fill(AlanKodiRoomChrome.line)
                                        .frame(height: 1)
                                        .padding(.leading, AlanKodiRoomChrome.side)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: maxHeight)
                }
            }
            .background(AlanKodiRoomChrome.surface)
        }
    }
}

struct AlanKodiRoomCardHost: View {
    let message: ChatMessage
    let time: String

    var body: some View {
        let meta = message.payloadJSON.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(GroupSenderMeta.self, from: $0) }
        let welcome = meta?.kodiScope == "welcome"
        let mention = welcomeMention(in: message.text)
        AlanKodiRoomCard(
            text: message.text,
            time: time,
            welcome: welcome,
            privateOnly: meta?.kodiScope == "private",
            mention: mention
        )
    }

    private func welcomeMention(in text: String) -> String? {
        guard let at = text.firstIndex(of: "@") else { return nil }
        let rest = text[at...]
        let end = rest.firstIndex(where: { $0 == " " || $0 == "!" || $0 == "\n" }) ?? rest.endIndex
        let token = String(rest[..<end])
        return token.count > 1 ? token : nil
    }
}
