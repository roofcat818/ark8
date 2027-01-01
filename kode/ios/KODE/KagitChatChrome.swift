import SwiftUI
import KODECore

struct KagitBackButton: View {
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Kagit.ink)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Kagit.sheet))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Kagit.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .frame(width: 44, height: 44)
        .accessibilityLabel(label)
    }
}

struct KagitChatHeader: View {
    var name: String
    var status: String
    var personID: String?
    var character: SparkCharacterID?
    var callTitle: String = "Ara"
    var onBack: () -> Void
    var onPerson: () -> Void
    var onCall: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            KagitBackButton(label: "Sohbetler", action: onBack)
            Button(action: onPerson) {
                HStack(spacing: 10) {
                    if let character {
                        KagitPersonFace(personID: personID, name: name, character: character, avatarSize: 36)
                    } else {
                        Circle().fill(Kagit.well).frame(width: 36, height: 36)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Kagit.ink)
                            .lineLimit(1)
                        Text(status)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Kagit.pine)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(callTitle, action: onCall)
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(Kagit.sheet)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Kagit.ink))
                .accessibilityLabel(callTitle)
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .background(Kagit.paper)
    }
}

struct KagitComposerShell<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, 10)
            .frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Kagit.sheet))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Kagit.line, lineWidth: 1))
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
    }
}

struct KagitComposerIcon: View {
    var systemName: String? = nil
    var text: String? = nil
    var label: String
    var active = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let text {
                    Text(text)
                        .font(.system(size: 11, weight: .heavy))
                } else if let systemName {
                    Image(systemName: systemName)
                        .font(.system(size: 15, weight: .semibold))
                }
            }
            .foregroundStyle(active ? Kagit.clay : Kagit.ink)
            .frame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Kagit.well))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
