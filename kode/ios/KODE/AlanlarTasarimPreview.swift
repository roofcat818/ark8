import SwiftUI

/// Throwaway Alanlar design mock. Shown only with `-KODEAlanlarTasarim`.
/// Not part of the shipping Alanlar flow.
struct AlanlarTasarimPreviewScreen: View {
    private var scene: String {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-KODEAlanlarScene"), args.indices.contains(index + 1) else {
            return "list"
        }
        return args[index + 1]
    }

    var body: some View {
        ZStack {
            Koz.ink.ignoresSafeArea()
            VStack(spacing: 0) {
                tasarimTopBar
                content
                tasarimBottomBar
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var content: some View {
        switch scene {
        case "chat":
            AlanTasarimChat(direction: .direct, masaActive: false, showRooms: false)
        case "masa":
            AlanTasarimChat(direction: .direct, masaActive: true, showRooms: false)
        case "rooms":
            AlanTasarimChat(direction: .direct, masaActive: false, showRooms: true)
        case "members":
            AlanTasarimChat(direction: .direct, masaActive: false, showRooms: false, sheet: .members)
        case "settings":
            AlanTasarimSettings()
        case "b-home":
            AlanTasarimStageHome()
        case "b-chat":
            AlanTasarimChat(direction: .stage, masaActive: false, showRooms: false)
        default:
            AlanTasarimList()
        }
    }

    private var tasarimTopBar: some View {
        HStack(spacing: 8) {
            KODELogo(size: 28)
            HStack(spacing: 4) {
                topIcon("music.note")
                topIcon("bell")
                topIcon("leaf")
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Koz.layer.opacity(0.85)))
            Spacer(minLength: 2)
            Circle()
                .fill(Koz.layer)
                .frame(width: 40, height: 40)
                .overlay(Image(systemName: "sparkles").font(.system(size: 15, weight: .semibold)).foregroundStyle(Koz.spark))
            Circle()
                .fill(LinearGradient(colors: [Koz.apricot, Koz.ember], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 40, height: 40)
                .overlay(Image(systemName: "square.and.pencil").font(.system(size: 15, weight: .bold)).foregroundStyle(Koz.onEmber))
        }
        .padding(.horizontal, 14)
        .frame(height: 58)
        .background(Koz.surface)
    }

    private func topIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Koz.paper)
            .frame(width: 32, height: 32)
    }

    private var tasarimBottomBar: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(spacing: 4) {
                tab("Sohbetler", "bubble.left.and.text.bubble.right", selected: false)
                tab("Alanlar", "hexagon", selected: true)
                tab("Ayarlar", "gearshape", selected: false)
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Koz.surface.opacity(0.96)))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Koz.line, lineWidth: 1))

            ZStack(alignment: .bottomTrailing) {
                Circle()
                    .fill(Color(hex: "F4A6C8"))
                    .frame(width: 54, height: 54)
                    .overlay(
                        Image(systemName: "face.smiling")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundStyle(Color(hex: "2A1620"))
                    )
                    .overlay(Circle().stroke(Koz.spark.opacity(0.8), lineWidth: 2))
                Circle()
                    .fill(Koz.ok)
                    .frame(width: 14, height: 14)
                    .overlay(Circle().stroke(Koz.ink, lineWidth: 2))
            }
            .frame(width: 62, height: 62)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(Koz.ink)
    }

    private func tab(_ title: String, _ icon: String, selected: Bool) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
            Text(title)
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(selected ? Koz.apricot : Koz.muted)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(selected ? Koz.apricot.opacity(0.14) : Color.clear)
        )
    }
}

private enum AlanTasarimDirection {
    case direct
    case stage
}

private enum AlanTasarimSheet {
    case members
}

private struct AlanTasarimList: View {
    private let rows: [(String, String, String, String, Int, Bool)] = [
        ("Kod Ekibi", "K", "Mert: Sohbet odasında iki kişiyiz.", "04:52", 2, true),
        ("Gece Atölyesi", "G", "Kodi: Oylama 18:00'de kapanır.", "Dün", 0, true),
        ("Sahil", "S", "Deniz bir fotoğraf gönderdi.", "Sal", 0, false),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Alanlar")
                    .font(.system(size: 32, weight: .bold, design: .serif))
                    .foregroundStyle(Koz.paper)
                Spacer()
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Koz.onEmber)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Koz.ember))
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 12)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Koz.dim)
                Text("Alan veya oda ara")
                    .foregroundStyle(Koz.dim)
                Spacer()
            }
            .font(.system(size: 15))
            .padding(.horizontal, 14)
            .frame(height: 42)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Koz.layer))
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(rows, id: \.0) { row in
                        alanRow(row)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
        }
    }

    private func alanRow(_ row: (String, String, String, String, Int, Bool)) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Koz.raised)
                .frame(width: 52, height: 52)
                .overlay(
                    Text(row.1)
                        .font(.system(size: 20, weight: .bold, design: .serif))
                        .foregroundStyle(Koz.apricot)
                )
                .overlay(alignment: .bottomTrailing) {
                    if row.5 {
                        Circle()
                            .fill(Koz.ok)
                            .frame(width: 12, height: 12)
                            .overlay(Circle().stroke(Koz.surface, lineWidth: 2))
                            .offset(x: 2, y: 2)
                    }
                }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(row.0)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Koz.paper)
                    Spacer()
                    Text(row.3)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Koz.dim)
                }
                HStack(spacing: 6) {
                    Text(row.2)
                        .font(.system(size: 13))
                        .foregroundStyle(Koz.muted)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if row.4 > 0 {
                        Text("\(row.4)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Koz.onEmber)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Koz.ember))
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Koz.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Koz.line.opacity(0.8), lineWidth: 1))
    }
}

private struct AlanTasarimChat: View {
    var direction: AlanTasarimDirection
    var masaActive: Bool
    var showRooms: Bool
    var sheet: AlanTasarimSheet? = nil

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                header
                if masaActive {
                    masaStage
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        dayChip
                        kodiLine
                        memberLine(name: "Mert", tint: Color(hex: "C4B5FD"), text: "Sohbet odasında iki kişiyiz.", time: "04:52")
                        memberLine(name: "Mert", tint: Color(hex: "C4B5FD"), text: "Katılmak isteyen yazsın.", time: "04:52")
                        mineLine("Ben de geliyorum.", time: "04:53")
                        if masaActive {
                            systemLine("Deniz masaya oturdu.")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                }
                if !masaActive {
                    masaDock
                }
                composer
            }

            if showRooms {
                Color.black.opacity(0.45).ignoresSafeArea()
                roomSheet
            }
            if sheet == .members {
                Color.black.opacity(0.45).ignoresSafeArea()
                membersSheet
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "chevron.left")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Koz.paper)
                .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text("Kod Ekibi")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                HStack(spacing: 4) {
                    Text(direction == .stage ? "Genel" : "Genel")
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                    Text("· 5 üye")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Koz.muted)
            }
            Spacer()
            Text("2 masada")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(masaActive ? Koz.onEmber : Koz.ok)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(masaActive ? Koz.ember : Koz.ok.opacity(0.16)))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Koz.surface)
    }

    private var dayChip: some View {
        Text("Bugün")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Koz.dim)
            .frame(maxWidth: .infinity)
    }

    private var kodiLine: some View {
        HStack(alignment: .top, spacing: 8) {
            kodiAvatar
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("Alan Kodi")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Koz.paper)
                    Text("BOT")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Koz.spark)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Koz.spark.opacity(0.16)))
                    Text("04:50")
                        .font(.system(size: 11))
                        .foregroundStyle(Koz.dim)
                }
                Text("Bu hafta sonu piknik için oylama açıldı. Genel odasından oy verebilirsiniz.")
                    .font(.system(size: 15))
                    .foregroundStyle(Koz.paper)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Koz.layer))
                HStack(spacing: 8) {
                    pollChip("Evet · 3", selected: true)
                    pollChip("Hayır · 1", selected: false)
                }
            }
            Spacer(minLength: 24)
        }
    }

    private func pollChip(_ title: String, selected: Bool) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(selected ? Koz.onEmber : Koz.paper)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(selected ? Koz.apricot : Koz.raised))
    }

    private func memberLine(name: String, tint: Color, text: String, time: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(tint)
                .frame(width: 32, height: 32)
                .overlay(Text(String(name.prefix(1))).font(.system(size: 13, weight: .bold)).foregroundStyle(Koz.ink))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Koz.paper)
                    Text(time)
                        .font(.system(size: 11))
                        .foregroundStyle(Koz.dim)
                }
                Text(text)
                    .font(.system(size: 15))
                    .foregroundStyle(Koz.paper)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Koz.raised))
            }
            Spacer(minLength: 28)
        }
    }

    private func mineLine(_ text: String, time: String) -> some View {
        HStack {
            Spacer(minLength: 48)
            VStack(alignment: .trailing, spacing: 3) {
                Text(text)
                    .font(.system(size: 15))
                    .foregroundStyle(Koz.bubbleMineText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(LinearGradient(colors: [Koz.bubbleMineStart, Koz.bubbleMineEnd], startPoint: .top, endPoint: .bottom))
                    )
                Text(time)
                    .font(.system(size: 11))
                    .foregroundStyle(Koz.dim)
            }
        }
    }

    private func systemLine(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Koz.muted)
            .frame(maxWidth: .infinity)
    }

    private var kodiAvatar: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Koz.raised)
            .frame(width: 32, height: 32)
            .overlay(
                Image(systemName: "cpu")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Koz.apricot)
            )
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Koz.spark.opacity(0.55), lineWidth: 1))
    }

    private var masaDock: some View {
        HStack(spacing: 10) {
            HStack(spacing: -8) {
                seatDot(Color(hex: "C4B5FD"))
                seatDot(Color(hex: "F9A8D4"))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Canlı Masa")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                Text("Mert ve Deniz konuşuyor")
                    .font(.system(size: 11))
                    .foregroundStyle(Koz.muted)
            }
            Spacer()
            Text("Katıl")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Koz.onEmber)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(Koz.ember))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Koz.surface)
        .overlay(alignment: .top) { Rectangle().fill(Koz.line).frame(height: 0.5) }
    }

    private func seatDot(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 26, height: 26)
            .overlay(Circle().stroke(Koz.surface, lineWidth: 2))
    }

    private var masaStage: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Sohbet Masası")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                Spacer()
                Text("2 / 8")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Koz.muted)
            }
            HStack(spacing: 18) {
                masaPerson("Mert", Color(hex: "C4B5FD"), speaking: true)
                masaPerson("Deniz", Color(hex: "F9A8D4"), speaking: false)
                masaEmpty
                masaEmpty
            }
            HStack(spacing: 10) {
                masaControl("mic.fill", "Sessiz")
                masaControl("speaker.wave.2.fill", "Hoparlör")
                Text("Ayrıl")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Koz.paper)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Koz.danger.opacity(0.9)))
            }
        }
        .padding(14)
        .background(Koz.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(Koz.line).frame(height: 0.5) }
    }

    private func masaPerson(_ name: String, _ color: Color, speaking: Bool) -> some View {
        VStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 52, height: 52)
                .overlay(Circle().stroke(speaking ? Koz.ok : Color.clear, lineWidth: 2.5))
            Text(name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Koz.paper)
        }
    }

    private var masaEmpty: some View {
        VStack(spacing: 6) {
            Circle()
                .stroke(Koz.lineStrong, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .frame(width: 52, height: 52)
                .overlay(Image(systemName: "plus").foregroundStyle(Koz.dim))
            Text("Boş")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Koz.dim)
        }
    }

    private func masaControl(_ icon: String, _ title: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
            Text(title)
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(Koz.paper)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Koz.raised))
    }

    private var composer: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Koz.paper)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Koz.raised))
            Text("Genel odasına yaz")
                .font(.system(size: 15))
                .foregroundStyle(Koz.dim)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "arrow.up")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Koz.onEmber)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Koz.ember))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Koz.ink)
    }

    private var roomSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule().fill(Koz.lineStrong).frame(width: 36, height: 4).frame(maxWidth: .infinity).padding(.top, 8)
            Text("Odalar")
                .font(.system(size: 20, weight: .bold, design: .serif))
                .foregroundStyle(Koz.paper)
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 8)
            roomRow("Genel", detail: "Mert: Katılmak isteyen yazsın.", badge: "2", selected: true)
            roomRow("Duyurular", detail: "Kodi: Piknik oylaması açık.", badge: nil, selected: false)
            roomRow("Tasarım", detail: "Henüz mesaj yok.", badge: nil, selected: false)
            roomRow("Sohbet", detail: "Masa · 2 kişi konuşuyor", badge: nil, selected: false, live: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 390)
        .background(Koz.surface)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.bottom, 0)
    }

    private func roomRow(_ name: String, detail: String, badge: String?, selected: Bool, live: Bool = false) -> some View {
        HStack(spacing: 12) {
            Image(systemName: live ? "waveform" : "number")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(live ? Koz.ok : Koz.muted)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Koz.muted)
                    .lineLimit(1)
            }
            Spacer()
            if let badge {
                Text(badge)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Koz.onEmber)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Koz.ember))
            }
            if selected {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Koz.apricot)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .background(selected ? Koz.apricot.opacity(0.08) : Color.clear)
    }

    private var membersSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule().fill(Koz.lineStrong).frame(width: 36, height: 4).frame(maxWidth: .infinity).padding(.top, 8)
            HStack {
                Text("Üyeler")
                    .font(.system(size: 20, weight: .bold, design: .serif))
                    .foregroundStyle(Koz.paper)
                Spacer()
                Text("Davet et")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Koz.onEmber)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Koz.ember))
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 6)

            memberRow("Kaan", role: "Yönetici", color: Color(hex: "F4A6C8"), online: true)
            memberRow("Ayşe", role: "Yönetici", color: Color(hex: "F9A8D4"), online: false)
            memberRow("Deniz", role: "Üye", color: Color(hex: "FDBA74"), online: true)
            memberRow("Mert", role: "Üye", color: Color(hex: "C4B5FD"), online: true)
            memberRow("Ece", role: "Üye", color: Color(hex: "FDE68A"), online: false)
            HStack(spacing: 10) {
                kodiAvatar
                VStack(alignment: .leading, spacing: 2) {
                    Text("Alan Kodi")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Koz.paper)
                    Text("Sohbetin içinde durur")
                        .font(.system(size: 12))
                        .foregroundStyle(Koz.muted)
                }
                Spacer()
                Text("BOT")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Koz.spark)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 470)
        .background(Koz.surface)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func memberRow(_ name: String, role: String, color: Color, online: Bool) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(color)
                .frame(width: 36, height: 36)
                .overlay(alignment: .bottomTrailing) {
                    if online {
                        Circle().fill(Koz.ok).frame(width: 10, height: 10).overlay(Circle().stroke(Koz.surface, lineWidth: 2))
                    }
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                Text(role)
                    .font(.system(size: 12))
                    .foregroundStyle(Koz.muted)
            }
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 7)
    }
}

private struct AlanTasarimSettings: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                Text("Alan ayarları")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Koz.surface)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: "3D6F99"), Color(hex: "1C3148")], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(height: 112)
                        .overlay(alignment: .bottomLeading) {
                            HStack(spacing: 10) {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Koz.raised)
                                    .frame(width: 44, height: 44)
                                    .overlay(Text("K").font(.system(size: 18, weight: .bold, design: .serif)).foregroundStyle(Koz.apricot))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Kod Ekibi")
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundStyle(.white)
                                    Text("5 üye · 4 oda")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.8))
                                }
                            }
                            .padding(12)
                        }

                    settingsRow("Odalar", "4 oda")
                    settingsRow("Üyeler ve davet", "5 kişi")
                    settingsRow("Alan Kodi", "Açık")
                    settingsRow("Bildirimler", "Tümü")
                    settingsRow("Kapak", "Var")

                    Text("Alandan ayrıl")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Koz.danger)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Koz.danger.opacity(0.12)))
                }
                .padding(16)
            }
        }
    }

    private func settingsRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Koz.paper)
            Spacer()
            Text(value)
                .font(.system(size: 14))
                .foregroundStyle(Koz.muted)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Koz.dim)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Koz.surface))
    }
}

private struct AlanTasarimStageHome: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "chevron.left")
                    .foregroundStyle(Koz.paper)
                Spacer()
                Text("Kod Ekibi")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                Spacer()
                Image(systemName: "ellipsis")
                    .foregroundStyle(Koz.paper)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: "4C7EA8"), Color(hex: "1A2740")], startPoint: .top, endPoint: .bottom))
                        .frame(height: 148)
                        .overlay(alignment: .bottomLeading) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Kod Ekibi")
                                    .font(.system(size: 26, weight: .bold, design: .serif))
                                    .foregroundStyle(.white)
                                Text("5 üye · masa açık")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.82))
                            }
                            .padding(16)
                        }

                    Text("ODALAR")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Koz.dim)
                        .padding(.horizontal, 4)

                    stageRoom("Genel", "Son mesaj 04:52", "2 yeni", live: false)
                    stageRoom("Duyurular", "Kodi oylama açtı", nil, live: false)
                    stageRoom("Tasarım", "Sessiz", nil, live: false)
                    stageRoom("Sohbet masası", "Mert ve Deniz konuşuyor", "Canlı", live: true)
                }
                .padding(16)
            }
        }
    }

    private func stageRoom(_ name: String, _ detail: String, _ badge: String?, live: Bool) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(live ? Koz.ok.opacity(0.16) : Koz.raised)
                .frame(width: 42, height: 42)
                .overlay(
                    Image(systemName: live ? "waveform" : "number")
                        .foregroundStyle(live ? Koz.ok : Koz.apricot)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Koz.paper)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Koz.muted)
            }
            Spacer()
            if let badge {
                Text(badge)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(live ? Koz.ok : Koz.ember)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Koz.dim)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Koz.surface))
    }
}
