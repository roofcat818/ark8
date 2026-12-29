import SwiftUI
import UIKit
import KODECore

// MARK: - Varsayılan profil fotoğrafı

struct KODEDefaultProfilePhoto: View {
    var body: some View {
        Image("KODEDefaultPhoto")
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .accessibilityHidden(true)
    }
}

struct OwnProfilePhotoThumb: View {
    @EnvironmentObject var model: AppModel
    var size: CGFloat = 64

    var body: some View {
        let shape = Koz.fold(size * 0.32, sharp: size * 0.1)
        Group {
            if let image = model.profileImage() {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                KODEDefaultProfilePhoto()
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.stroke(Koz.ember.opacity(0.6), lineWidth: 1.5))
    }
}

// MARK: - Oda satırını kaydırarak silme

struct AlanRoomSwipeRow<Content: View>: View {
    var isOpen: Bool
    var onOpenChange: (Bool) -> Void
    var onDelete: () -> Void
    @ViewBuilder var content: () -> Content
    @GestureState private var drag: CGFloat = 0

    private let reveal: CGFloat = 78

    private var offset: CGFloat {
        let base: CGFloat = isOpen ? -reveal : 0
        return min(0, max(-reveal * 1.6, base + drag))
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            Button(action: onDelete) {
                VStack(spacing: 2) {
                    Image(systemName: "trash.fill").font(.system(size: 15, weight: .bold))
                    Text("Sil").font(KozFont.body(11, weight: .bold, relativeTo: .caption2))
                }
                .foregroundStyle(Color.white)
                .frame(width: max(reveal, -offset))
                .frame(maxHeight: .infinity)
                .background(Koz.danger)
            }
            .buttonStyle(.plain)
            .opacity(offset < 0 ? 1 : 0)
            .accessibilityHidden(!isOpen)
            content()
                .background(Koz.layer)
                .offset(x: offset)
                .overlay {
                    if isOpen {
                        Color.clear
                            .contentShape(Rectangle())
                            .padding(.trailing, reveal)
                            .onTapGesture { onOpenChange(false) }
                    }
                }
        }
        .clipped()
        .simultaneousGesture(
            DragGesture(minimumDistance: 18)
                .updating($drag) { value, state, _ in
                    guard abs(value.translation.width) > abs(value.translation.height) * 1.4 else { return }
                    state = value.translation.width
                }
                .onEnded { value in
                    let dx = value.translation.width
                    guard abs(dx) > abs(value.translation.height) * 1.4 else { return }
                    if dx < -reveal * 1.8 {
                        onDelete()
                    } else if dx < -30 {
                        onOpenChange(true)
                    } else if dx > 20 {
                        onOpenChange(false)
                    }
                }
        )
    }
}

// MARK: - KODE World simgesi

/// KODE World: Köz renkli dünya, yörünge halkası ve küçük kıvılcım.
struct KODEWorldIcon: View {
    var size: CGFloat = 18
    var monochrome = false

    var body: some View {
        Canvas { ctx, canvas in
            let s = min(canvas.width, canvas.height)
            let c = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
            let r = s * 0.34
            let lw = max(1, s * 0.085)
            let shade: GraphicsContext.Shading = monochrome
                ? .foreground
                : .linearGradient(Gradient(colors: [Koz.apricot, Koz.ember]), startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: s, y: s))
            let globe = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            if !monochrome { ctx.fill(globe, with: .color(Koz.ember.opacity(0.22))) }
            ctx.stroke(globe, with: shade, lineWidth: lw)
            let meridian = Path(ellipseIn: CGRect(x: c.x - r * 0.45, y: c.y - r, width: r * 0.9, height: r * 2))
            ctx.stroke(meridian, with: shade, lineWidth: lw * 0.7)
            var equator = Path()
            equator.move(to: CGPoint(x: c.x - r, y: c.y))
            equator.addLine(to: CGPoint(x: c.x + r, y: c.y))
            ctx.stroke(equator, with: shade, lineWidth: lw * 0.7)
            var orbit = ctx
            orbit.translateBy(x: c.x, y: c.y)
            orbit.rotate(by: .degrees(-28))
            let ring = Path(ellipseIn: CGRect(x: -s * 0.48, y: -s * 0.15, width: s * 0.96, height: s * 0.3))
            orbit.stroke(ring.trimmedPath(from: 0, to: 0.5), with: monochrome ? .foreground : .color(Koz.paper), style: StrokeStyle(lineWidth: lw * 0.8, lineCap: .round))
            let star = CGPoint(x: c.x + s * 0.33, y: c.y - s * 0.33)
            let k = s * 0.14
            var spark = Path()
            spark.move(to: CGPoint(x: star.x, y: star.y - k))
            spark.addQuadCurve(to: CGPoint(x: star.x + k, y: star.y), control: star)
            spark.addQuadCurve(to: CGPoint(x: star.x, y: star.y + k), control: star)
            spark.addQuadCurve(to: CGPoint(x: star.x - k, y: star.y), control: star)
            spark.addQuadCurve(to: CGPoint(x: star.x, y: star.y - k), control: star)
            ctx.fill(spark, with: monochrome ? .foreground : .color(Koz.spark))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct KODEWorldPill: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                KODEWorldIcon(size: 17)
                Text("KODE World")
                    .font(KozFont.body(12.5, weight: .semibold, relativeTo: .footnote))
                    .foregroundStyle(Koz.paper)
                    .lineLimit(1)
            }
            .padding(.leading, 9)
            .padding(.trailing, 12)
            .frame(minHeight: 30)
            .background(Capsule().fill(LinearGradient(colors: [Koz.ember.opacity(0.22), Koz.layer], startPoint: .leading, endPoint: .trailing)))
            .overlay(Capsule().stroke(Koz.ember.opacity(0.55), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(KODEPressButtonStyle())
    }
}
