import SwiftUI
import KODECore

enum KODEAvatarStyle {
    case classicOne
    case classicTwo
    case spark
    case mistik
    case duman
    case pera
    case kaptan
    case yanki
    case lop
    case minder
    case sakal
    static func from(preset: String) -> KODEAvatarStyle {
        switch AvatarPreset.parse(preset) {
        case .mistik: return .mistik
        case .duman: return .duman
        case .pera: return .pera
        case .kaptan: return .kaptan
        case .yanki: return .yanki
        case .lop: return .lop
        case .minder: return .minder
        case .sakal: return .sakal
        case .spark: return .spark
        case .classicTwo: return .classicTwo
        case .classicOne: return .classicOne
        }
    }

    static func from(preset: AvatarPreset) -> KODEAvatarStyle {
        from(preset: preset.rawValue)
    }
}

struct KODEMascotAvatar: View {
    var style: KODEAvatarStyle
    var size: CGFloat
    var accent: Color
    var animated: Bool = true

    var body: some View {
        if style == .mistik {
            // Circular character with its even circular frame, same as everywhere else.
            MistikProfileBadge(size: size, animated: animated)
        } else if style == .duman {
            SparkCharacterBadge(character: .duman, size: size, animated: animated)
        } else if style == .pera {
            SparkCharacterBadge(character: .pera, size: size, animated: animated)
        } else if style == .kaptan {
            SparkCharacterBadge(character: .kaptan, size: size, animated: animated)
        } else if style == .yanki {
            SparkCharacterBadge(character: .yanki, size: size, animated: animated)
        } else if style == .lop {
            SparkCharacterBadge(character: .lop, size: size, animated: animated)
        } else if style == .minder {
            SparkCharacterBadge(character: .minder, size: size, animated: animated)
        } else if style == .sakal {
            SparkCharacterBadge(character: .sakal, size: size, animated: animated)
        } else {
            mascotBody
        }
    }

    private var mascotBody: some View {
        TimelineView(.animation(minimumInterval: style == .spark && animated ? 1.0 / 24.0 : 10, paused: style != .spark || !animated)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let pulse = style == .spark && animated ? 0.5 + 0.5 * sin(t * 1.7) : 0.5
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: colors,
                            center: .topLeading,
                            startRadius: 2,
                            endRadius: size
                        )
                    )
                Circle()
                    .stroke(Color.white.opacity(style == .spark ? 0.35 + 0.25 * pulse : 0.28), lineWidth: max(1.2, size * 0.035))
                    .padding(size * 0.08)
                Image(systemName: symbol)
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .white.opacity(style == .spark ? 0.55 : 0.2), radius: style == .spark && animated ? 6 : 1)
                    .scaleEffect(style == .spark && animated ? 0.96 + 0.06 * pulse : 1)
                if style == .spark {
                    ForEach(0..<3, id: \.self) { index in
                        Image(systemName: "sparkle")
                            .font(.system(size: size * 0.12, weight: .bold))
                            .foregroundStyle(Color(hex: "FFF4C2"))
                            .offset(y: -size * 0.34)
                            .rotationEffect(.degrees(Double(index) * 120 + (animated ? t * 40 : 0)))
                    }
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay {
                if style == .spark {
                    KlasikSparkRingOverlay(size: size, animated: animated)
                }
            }
        }
        .frame(width: size, height: size)
    }

    private var colors: [Color] {
        switch style {
        case .classicOne:
            return [Color(hex: "6EE7A8"), Color(hex: "0F766E"), Color(hex: "07080C")]
        case .classicTwo:
            return [Color(hex: "93C5FD"), Color(hex: "1E3A8A"), Color(hex: "07080C")]
        case .spark:
            return [Color(hex: "FFF4C2"), Color(hex: "F5B544"), Color(hex: "7C3AED")]
        case .mistik:
            return [MistikPalette.turquoise, MistikPalette.stageBg, MistikPalette.deepBg]
        case .duman:
            return [DumanPalette.amber, DumanPalette.flame, DumanPalette.deepBg]
        case .pera:
            return [PeraPalette.pink, PeraPalette.crimson, PeraPalette.deepBg]
        case .kaptan:
            return [KaptanPalette.paperGold, KaptanPalette.turquoise, KaptanPalette.deepBg]
        case .yanki:
            return [YankiPalette.cobalt, YankiPalette.roseHair, YankiPalette.deepBg]
        case .lop: return OzelPalette.of(.lop).background
        case .minder: return OzelPalette.of(.minder).background
        case .sakal: return OzelPalette.of(.sakal).background
        }
    }

    private var symbol: String {
        switch style {
        case .classicOne: return "person.fill"
        case .classicTwo: return "moon.fill"
        case .spark, .mistik: return "sparkles"
        case .duman: return "flame.fill"
        case .pera: return "eyes"
        case .kaptan: return "pianokeys"
        case .yanki: return "drop.fill"
        case .lop: return "bubbles.and.sparkles.fill"
        case .minder: return "heart.circle.fill"
        case .sakal: return "cup.and.saucer.fill"
        }
    }
}

struct AvatarFrameRing: View {
    var frameID: String?
    var size: CGFloat
    var animated: Bool = true

    var body: some View {
        if SparkCharacterID.from(frameID: frameID) != nil {
            // Spark character frames are drawn inside SparkCharacterBadge.
            EmptyView()
        } else if frameID == "spark" {
            KlasikSparkRingOverlay(size: size, animated: animated)
        }
    }
}

struct AvatarPresetPicker: View {
    @EnvironmentObject var model: AppModel
    var includeSpark: Bool = true
    var onPick: (AvatarPreset) -> Void

    private var shownPresets: [AvatarPreset] {
        let base = includeSpark ? AvatarPreset.allCases : AvatarPreset.allCases.filter { $0.isFree }
        return base.sorted { lhs, rhs in
            let leftOwned = lhs.requiredStoreItemID.map { model.ownedSparkItems.contains($0) } ?? true
            let rightOwned = rhs.requiredStoreItemID.map { model.ownedSparkItems.contains($0) } ?? true
            return leftOwned && !rightOwned
        }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(shownPresets) { preset in
                let locked = preset.requiredStoreItemID.map { !model.ownedSparkItems.contains($0) } ?? false
                Button {
                    if locked {
                        model.showSpark = true
                        return
                    }
                    onPick(preset)
                } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            if let ch = preset.sparkCharacter {
                                SparkCharacterBadge(
                                    character: ch,
                                    size: 54,
                                    animated: !model.pausesAmbientMotion,
                                    interactive: false,
                                    frameStyle: model.profile.frameStyle(for: ch)
                                )
                            } else if preset == .classicOne {
                                KODEDefaultProfilePhoto(seed: model.kodeID)
                                    .frame(width: 54, height: 54)
                                    .clipShape(Circle())
                            } else {
                                KODEMascotAvatar(style: KODEAvatarStyle.from(preset: preset), size: 54, accent: model.palette.accent, animated: preset.isSparkPremium && !model.pausesAmbientMotion)
                                AvatarFrameRing(frameID: preset.frameID, size: 54, animated: !model.pausesAmbientMotion)
                            }
                            if locked {
                                Circle().fill(Color.black.opacity(0.45)).frame(width: 54, height: 54)
                                Image(systemName: "lock.fill")
                                    .foregroundStyle(Color(hex: "F5B544"))
                                    .shadow(color: Color(hex: "F5B544").opacity(0.8), radius: 6)
                            }
                        }
                        .allowsHitTesting(false)
                        Text(preset.turkishLabel).font(.caption2.weight(.semibold))
                        if locked {
                            Text("Mağaza")
                                .font(.caption2)
                                .foregroundStyle(model.palette.secondary)
                        }
                    }
                    .padding(8)
                    .background(model.profile.avatarPreset == preset ? model.palette.accent.opacity(0.22) : model.palette.elevated)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(KODEPressButtonStyle())
                }
            }
            .padding(.vertical, 2)
        }
    }
}

struct ContactAvatarView: View {
    @EnvironmentObject var model: AppModel
    let contact: Contact
    var size: CGFloat = 44
    var isAnimated: Bool = false
    var showsOnlineDot: Bool = false

    private var shownPresence: PresenceStatus {
        _ = model.presenceClock
        return contact.displayedPresence
    }

    private var showsPresenceDot: Bool {
        showsOnlineDot && !contact.aboutHidden
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            KAvatar(name: contact.shownName, personID: contact.id, size: size, animated: isAnimated)
            if showsPresenceDot {
                PresenceDot(status: shownPresence, size: max(11, size * 0.28))
                    .padding(2)
                    .background(Circle().fill(model.palette.background))
                    .offset(x: 2, y: 2)
            }
        }
        .frame(width: size + 8, height: size + 8)
    }
}
