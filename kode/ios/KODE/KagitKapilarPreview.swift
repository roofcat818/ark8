import SwiftUI

/// ui-01 Kapılar yerleşimi. Aşama 1 kabul görüntüsü için DEBUG önizlemesi.
/// Üretim gezinmesine yeni bir kapı ekranı eklemez.
struct KagitKapilarPreview: View {
    var selectedTab: Int = 0
    var onSelectTab: ((KagitTab) -> Void)? = nil

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / 390, geo.size.height / 844)
            ZStack(alignment: .top) {
                Kagit.paper
                VStack(spacing: 0) {
                    Color.clear.frame(height: 62)
                    header
                    Spacer(minLength: 0)
                }
                doors
                note
                VStack {
                    Spacer(minLength: 0)
                    KagitTabBar(selectedTab: selectedTab) { tab in
                        onSelectTab?(tab)
                    }
                }
            }
            .frame(width: 390, height: 844)
            .scaleEffect(scale, anchor: .top)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .background(Kagit.paper.ignoresSafeArea())
        .ignoresSafeArea()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image("KODELogo")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 26, height: 26)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text("KODE")
                    .font(KagitFont.brand)
                    .tracking(1.44)
                    .foregroundStyle(Kagit.ink)
            }
            Text("Dört kapı.\nHepsi yerinde.")
                .font(KagitFont.display)
                .foregroundStyle(Kagit.ink)
                .lineSpacing(30 * 0.05)
                .padding(.top, 14)
            Text("Alt bar uygulamanın haritası. Spark artık üst köşede saklı değil; Sahne olarak ortada duruyor.")
                .font(KagitFont.lead)
                .foregroundStyle(Kagit.muted)
                .lineSpacing(14 * 0.4)
                .padding(.top, 8)
        }
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var doors: some View {
        VStack(spacing: 10) {
            door("1", "Sohbet", "DM, grup, kişiler, arama geçmişi, Ses İzi", Kagit.clay, .sohbet)
            door("2", "Alan", "Topluluk, metin ve ses odaları, Masa, davet", Kagit.pine, .alan)
            door("3", "Sahne", "Karakter, iz, çember, görev, mağaza, stüdyo", Kagit.gold, .sahne)
            door("4", "Sen", "Profil, durum, müzik, gizlilik, ayarlar", Kagit.ink, .sen)
        }
        .padding(.horizontal, 16)
        .padding(.top, 230)
    }

    private func door(_ index: String, _ title: String, _ detail: String, _ tint: Color, _ tab: KagitTab) -> some View {
        Button {
            onSelectTab?(tab)
        } label: {
            KagitDoorRow(index: index, title: title, detail: detail, tint: tint)
        }
        .buttonStyle(.plain)
    }

    private var note: some View {
        VStack {
            Spacer(minLength: 0)
            Text("Bildirim ve şimdi çalan, üst şeritte kalır.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Kagit.muted)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 108)
        }
    }
}
