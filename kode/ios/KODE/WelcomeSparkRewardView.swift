import SwiftUI
import KODECore

struct WelcomeSparkRewardView: View {
    @EnvironmentObject var model: AppModel
    @State private var stage: Stage = .sealed

    private enum Stage { case sealed, opening, revealed }

    private var quiet: Bool {
        model.powerModeEnabled || model.settings.reduceMotion
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Button("Kapat") { model.showWelcomeSparkReward = false }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: "2DD4BF"))
                Spacer()
            }
            Text("✦ KLASİK SPARK ÖDÜLÜ")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color(hex: "2DD4BF"))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Color(hex: "2DD4BF").opacity(0.14))
                .clipShape(Capsule())
            Text(title)
                .font(.title2.weight(.heavy))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(Color(hex: "94A3B8"))
                .multilineTextAlignment(.center)
            Spacer()
            rewardStage
            Spacer()
            if stage == .revealed {
                Button("Profilime Tak") {
                    model.claimWelcomeClassicSpark()
                }
                .font(.headline.weight(.heavy))
                .foregroundStyle(Color(hex: "042F2E"))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color(hex: "2DD4BF"))
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            } else {
                Text("Tüm Spark ayarları ve seviye KODE World içindedir")
                    .font(.caption)
                    .foregroundStyle(Color(hex: "64748B"))
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RadialGradient(
                colors: [Color(hex: "2DD4BF").opacity(stage == .revealed ? 0.28 : 0.16), Color(hex: "07080C")],
                center: .center,
                startRadius: 20,
                endRadius: 320
            )
            .ignoresSafeArea()
        )
    }

    private var title: String {
        switch stage {
        case .sealed: return "Hoş geldin, \(model.ownNickname)!"
        case .opening: return "Kıvılcım uyanıyor..."
        case .revealed: return "Klasik Spark Avatarı Açıldı!"
        }
    }

    private var detail: String {
        switch stage {
        case .sealed: return "Görev ödülün hazır. Klasik Spark Avatarı için kapsüle dokun."
        case .opening: return "KODE kimliğinle eşleşiyor..."
        case .revealed: return "Mağazada satılmaz · KODE World görevleriyle gelişir"
        }
    }

    @ViewBuilder
    private var rewardStage: some View {
        switch stage {
        case .sealed:
            Button(action: openCapsule) {
                VStack(spacing: 8) {
                    Text("✦").font(.system(size: 42))
                    Text("DOKUN VE AÇ")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(.white)
                }
                .foregroundStyle(Color(hex: "2DD4BF"))
                .frame(width: 152, height: 152)
                .background(
                    LinearGradient(colors: [Color(hex: "16222B"), Color(hex: "0D111A")], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 34).stroke(Color(hex: "2DD4BF"), lineWidth: 2))
                .shadow(color: Color(hex: "2DD4BF").opacity(quiet ? 0.12 : 0.35), radius: 18)
            }
            .buttonStyle(KODEPressButtonStyle())
        case .opening:
            Text("✧")
                .font(.system(size: 52))
                .foregroundStyle(Color(hex: "F5B544"))
                .frame(width: 180, height: 180)
        case .revealed:
            VStack(spacing: 6) {
                KODEMascotAvatar(style: .spark, size: 92, accent: Color(hex: "2DD4BF"), animated: !quiet)
                Text("Klasik Spark")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.white)
                Text("ÜCRETSİZ · ÖZEL")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color(hex: "F5B544"))
            }
            .frame(width: 146, height: 146)
            .background(Color(hex: "0A1018"))
            .clipShape(Circle())
            .overlay(Circle().stroke(Color(hex: "2DD4BF"), lineWidth: 3))
        }
    }

    private func openCapsule() {
        if quiet {
            stage = .revealed
            return
        }
        stage = .opening
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            stage = .revealed
        }
    }
}
