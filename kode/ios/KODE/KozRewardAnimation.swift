import SwiftUI

/// Ödül alma düğmesi. İşlem sürerken içinde dolum ve kıvılcım döngüsü oynar.
struct KozClaimButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let icon: String
    let busy: Bool
    var usesSpark = true
    var action: () -> Void

    private var fill: AnyShapeStyle {
        usesSpark
            ? AnyShapeStyle(LinearGradient(colors: [Koz.apricot, Koz.ember, Color(hex: "E879F9"), Color(hex: "A78BFA")], startPoint: .leading, endPoint: .trailing))
            : AnyShapeStyle(Koz.teal)
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                if busy {
                    busyLayer
                } else {
                    Rectangle().fill(fill)
                    HStack(spacing: 6) {
                        Image(systemName: icon).font(.system(size: 12, weight: .bold))
                        Text(title).font(KozFont.body(13, weight: .bold, relativeTo: .footnote))
                    }
                    .foregroundStyle(usesSpark ? Color.white : Koz.onEmber)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(KODEPressButtonStyle())
        .accessibilityLabel(busy ? "Ödül hazırlanıyor" : title)
    }

    private var busyLayer: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0.5 : context.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Koz.raised
                    busyFill(t: t, width: geo.size.width)
                    if !reduceMotion {
                        sparks(t: t, size: geo.size)
                    }
                    HStack(spacing: 6) {
                        SparkEmblemShape()
                            .fill(Color.white)
                            .frame(width: 12, height: 12)
                            .rotationEffect(.degrees(t * 180))
                        Text("Hazırlanıyor")
                            .font(KozFont.body(13, weight: .bold, relativeTo: .footnote))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.4), radius: 2)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func busyFill(t: Double, width: CGFloat) -> some View {
        let phase = t.truncatingRemainder(dividingBy: 1.4) / 1.4
        let eased = 1 - pow(1 - phase, 2)
        return Rectangle()
            .fill(fill)
            .frame(width: max(0, width * CGFloat(0.12 + 0.88 * eased)))
            .opacity(phase > 0.85 ? 1 - (phase - 0.85) / 0.15 * 0.6 : 1)
    }

    private func sparks(t: Double, size: CGSize) -> some View {
        ZStack {
            ForEach(0..<7, id: \.self) { i in
                let seed = Double(i)
                let u = (t * 0.9 + seed * 0.17).truncatingRemainder(dividingBy: 1)
                SparkEmblemShape()
                    .fill(i.isMultiple(of: 2) ? Color.white : Koz.spark)
                    .frame(width: 6, height: 6)
                    .position(x: size.width * CGFloat(u), y: size.height * CGFloat(0.2 + 0.6 * ((seed * 0.37).truncatingRemainder(dividingBy: 1))))
                    .opacity(sin(u * .pi))
            }
        }
    }
}

struct KozClaimDone: View {
    let reward: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
            Text("Alındı · \(reward)").font(KozFont.body(13, weight: .bold, relativeTo: .footnote))
        }
        .foregroundStyle(Koz.onEmber)
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(LinearGradient(colors: [Koz.teal, Koz.ok], startPoint: .leading, endPoint: .trailing)))
        .transition(.scale(scale: 0.9).combined(with: .opacity))
    }
}

/// Ödül onaylanınca karttan saçılan Spark yıldızları ve yukarı uçan ödül.
struct KozRewardBurst: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let label: String
    @State private var go = false

    private let colors: [Color] = [Koz.spark, Koz.ok, Color(hex: "FF6F91"), Koz.apricot, Color(hex: "A78BFA")]

    var body: some View {
        ZStack {
            if !reduceMotion {
                ForEach(0..<14, id: \.self) { i in
                    particle(i)
                }
            }
            Text(label)
                .font(KozFont.display(16))
                .foregroundStyle(Koz.spark)
                .shadow(color: Koz.ink, radius: 4)
                .offset(y: go ? -70 : 20)
                .opacity(go ? 0 : 1)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.3)) { go = true }
        }
    }

    private func particle(_ i: Int) -> some View {
        let angle = Double(i) / 14 * 2 * Double.pi
        let distance: CGFloat = i.isMultiple(of: 2) ? 120 : 80
        return SparkEmblemShape()
            .fill(colors[i % colors.count])
            .frame(width: i.isMultiple(of: 3) ? 12 : 8, height: i.isMultiple(of: 3) ? 12 : 8)
            .offset(x: go ? CGFloat(cos(angle)) * distance : 0, y: 30 + (go ? CGFloat(sin(angle)) * distance * 0.6 : 0))
            .scaleEffect(go ? 0.4 : 1.2)
            .opacity(go ? 0 : 1)
    }
}
