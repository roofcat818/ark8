// Legal pages. TODO before release: replace the placeholders below and set LEGAL_DRAFT to false.
export const LEGAL_DRAFT = true;
export const LEGAL_UPDATED = "2026-12-29";
export const LEGAL_CONTACT_EMAIL = "iletisim@kode.app"; // TODO: placeholder, replace with the real address
export const LEGAL_CONTROLLER_NAME = ""; // TODO: data controller's full legal name
export const LEGAL_CONTROLLER_ADDRESS = ""; // TODO: data controller's postal address

type LegalDoc = { lang: "tr" | "en"; title: string; intro: string; alt: string; sections: Array<[string, string[]]> };

export const LEGAL_DOCS: Record<string, LegalDoc> = {
  "/gizlilik": {
    "lang": "tr",
    "title": "Gizlilik Politikası",
    "alt": "/en/privacy",
    "intro": "KODE, uçtan uca şifreli bir mesajlaşma uygulamasıdır. Bu politika, KODE'yi kullanırken hangi verilerin işlendiğini, nerede tutulduğunu ve nasıl silebileceğini anlatır. Veri sorumlusu: {{controller}}.",
    "sections": [
      [
        "Kısaca",
        [
          "Özel mesajların, grup ve Alan sohbetlerin, arkadaş akışı gönderilerin ve arkadaş hikâyelerin cihazında şifrelenir. Sunucularımız bunların içeriğini okuyamaz.",
          "Telefon numarası veya e-posta adresi istemiyoruz. Rehberine erişmiyoruz. Reklam, takip veya üçüncü taraf analiz aracı kullanmıyoruz. Kişisel verilerini satmıyoruz."
        ]
      ],
      [
        "Hesap bilgileri",
        [
          "Hesap oluşturduğunda KODE ADI, takma ad, hesabına bağlı kimlik özeti, açık anahtarlar, gelen kutusu kimliği, parolandan cihazda türetilen doğrulama değerinin özeti ve parolanla şifrelenmiş anahtar paketi saklanır. Parolan cihazından çıkmaz.",
          "İsteğe bağlı olarak seni davet eden hesabı belirtirsen bu bilgi de kaydedilir.",
          "KODE ADI ile bulunabilirliği Ayarlar'dan kapatabilirsin."
        ]
      ],
      [
        "Mesajlar ve aramalar",
        [
          "Mesajlar şifreli zarflar hâlinde iletilir. Teslim edilmeyi bekleyen şifreli zarflar en fazla 24 saat saklanır ve teslim alınınca silinir.",
          "Grup ve Alan üyelikleri, teslimat ve temizlik için kimlik özetleriyle sunucuda tutulur. Davet kartları kısa süreli saklanır.",
          "Sesli ve görüntülü aramalar şifrelidir. Bağlantı için Cloudflare'in TURN ve SFU altyapısı kullanılabilir. Doğrudan cihazlar arası bağlantıda karşı taraf IP adresini görebilir.",
          "Çevrimiçi durumun, bağlı olduğun kişilere anlık olarak iletilir."
        ]
      ],
      [
        "Akış, hikâyeler ve KODE World",
        [
          "Arkadaş akışı gönderileri ve hikâyeleri şifreli olarak depolanır. Sunucu yalnızca içeriğin türünü, yazarının kimlik özetini ve bitiş zamanını bilir. Hikâyeler 12 saat, gönderiler 24 saat sonra sona erer.",
          "KODE World hikâyeleri herkese açıktır ve şifrelenmez. Görsel, açıklama ve görünen ad 12 saat boyunca diğer KODE kullanıcılarına gösterilir.",
          "Spark (beğeni) kayıtları, görev ilerlemesi, seviye, Alan ve arama süreleri ile Spark mağazası envanteri hesabının kimlik özetine bağlı olarak tutulur."
        ]
      ],
      [
        "Şikayet ve engelleme",
        [
          "Bir içeriği veya kullanıcıyı şikayet ettiğinde şikayet edilen içerik ya da hesap, şikayet eden hesabın kimlik özeti ve seçtiğin neden kaydedilir. Şifreli arkadaş içeriğinin kendisi sunucuya açık olarak gönderilmez.",
          "Engellediğin hesaplar, bildirimleri ve içerikleri filtrelemek için saklanır."
        ]
      ],
      [
        "Bildirimler",
        [
          "Bildirimlere izin verirsen Apple'ın cihazına verdiği bildirim ve arama anahtarları ile bildirim tercihlerin saklanır. Bildirimler Apple Push Notification service üzerinden gönderilir ve mesaj içeriği taşımaz."
        ]
      ],
      [
        "Şifreli yedek",
        [
          "Hesabını başka bir cihazda geri yükleyebilmen için uygulama verilerinin cihazında şifrelenmiş bir yedeği sunucuda tutulur. Sunucu bu yedeği okuyamaz."
        ]
      ],
      [
        "Üçüncü taraf hizmetler",
        [
          "Cloudflare: Sunucu, depolama ve arama altyapımız Cloudflare üzerinde çalışır. Cloudflare bağlantı sırasında IP adresini işler.",
          "Apple: Bildirimler ve uygulama dağıtımı Apple üzerinden yapılır.",
          "KLIPY: GIF aradığında veya bir GIF görüntülediğinde cihazın doğrudan KLIPY'ye bağlanır. Bu sırada IP adresin, arama terimin ve görüntülenen GIF KLIPY'ye iletilir. KLIPY'nin kendi gizlilik politikası geçerlidir.",
          "Spotify: Spotify'ı bağlarsan uygulama yalnızca o an çalan parçayı okur. Spotify erişim anahtarları cihazının anahtar zincirinde tutulur. Parça bilgisi seçtiğin kişilere uçtan uca şifreli gönderilir. Albüm kapağı için Spotify'a doğrudan istek yapılır. Bağlantıyı Müzik ayarlarından istediğin zaman kesebilirsin.",
          "Apple Music: Seçersen cihazında çalan parça okunur ve aynı şekilde şifreli paylaşılır.",
          "Müzik bağlantısı paylaşırsan bağlantı, başlık bilgisini almak için sunucumuz üzerinden ilgili hizmete (Spotify, YouTube veya Apple Music) iletilir.",
          "Bağlantı önizlemesi açıksa, gönderdiğin bağlantının önizlemesi cihazından ilgili web sitesine bağlanılarak alınır. Sohbetteki video kartları ilgili video sağlayıcısından yüklenir."
        ]
      ],
      [
        "Cihaz izinleri",
        [
          "Kamera, mikrofon, fotoğraflar, Face ID, yerel ağ ve Apple Music izinleri yalnızca ilgili özelliği kullandığında istenir. Face ID verisi cihazından çıkmaz. Gönderdiğin fotoğraflardan konum bilgisi silinir."
        ]
      ],
      [
        "Teknik veriler",
        [
          "IP adresi, kötüye kullanımı sınırlamak ve hizmetin Türkiye'den kullanıldığını doğrulamak için anlık olarak işlenir. Sunucu kodumuz istek veya mesaj günlüğü tutmaz."
        ]
      ],
      [
        "Saklama ve silme",
        [
          "Hesap bilgileri ve şifreli yedek, hesabını silene kadar saklanır.",
          "Ayarlar > Hesabı imha et ile hesabını silebilirsin. Hesap kaydı, bildirim anahtarları, bekleyen mesajlar, şifreli yedek, akış ve KODE World içeriklerin ile grup üyeliklerin silinir; cihazındaki veriler temizlenir. Silinen KODE ADI 30 gün boyunca başkasına verilmez.",
          "Görev, Spark, şikayet ve engelleme kayıtları şu anda hesap silindiğinde otomatik silinmez. Bunların silinmesi için bize yazabilirsin.",
          "Oturumu kapattığında cihazdaki veriler temizlenir, şifreli yedeğin sunucuda kalır."
        ]
      ],
      [
        "Hakların ve iletişim",
        [
          "Kişisel verilerine ilişkin hakların KVKK Aydınlatma Metni'nde açıklanmıştır. Soruların için: {{email}}."
        ]
      ],
      [
        "Değişiklikler",
        [
          "Bu politika güncellenebilir. Güncel sürüm her zaman bu sayfada yayımlanır."
        ]
      ]
    ]
  },
  "/kvkk": {
    "lang": "tr",
    "title": "KVKK Aydınlatma Metni",
    "alt": "/en/kvkk",
    "intro": "6698 sayılı Kişisel Verilerin Korunması Kanunu'nun (KVKK) 10. maddesi uyarınca, KODE uygulamasını kullanırken işlenen kişisel verilerin hakkında seni bilgilendiriyoruz.",
    "sections": [
      [
        "Veri sorumlusu",
        [
          "Veri sorumlusu: {{controller}}",
          "Adres: {{address}}",
          "İletişim: {{email}}"
        ]
      ],
      [
        "İşlenen kişisel veriler",
        [
          "Kimlik ve hesap verileri: KODE ADI, takma ad, kimlik özeti, açık anahtarlar.",
          "İşlem güvenliği verileri: parola doğrulama özeti, başarısız giriş sayaçları, IP adresi (anlık).",
          "İletişim ve kullanım verileri: şifreli mesaj zarfları, grup ve Alan üyelikleri, bildirim anahtarları ve tercihleri, şifreli yedek.",
          "Görsel içerik: KODE World'de herkese açık paylaştığın görsel ve açıklama. Arkadaş akışı içerikleri yalnızca şifreli olarak işlenir.",
          "Etkileşim verileri: Spark kayıtları, görev ilerlemesi, mağaza envanteri, şikayet ve engelleme kayıtları."
        ]
      ],
      [
        "İşleme amaçları",
        [
          "Hesabın oluşturulması ve yönetilmesi, mesaj ve aramaların iletilmesi, bildirim gönderilmesi, akış ve hikâye özelliklerinin sunulması, yedekten geri yükleme, kötüye kullanımın önlenmesi, şikayetlerin incelenmesi ve hukuki yükümlülüklerin yerine getirilmesi."
        ]
      ],
      [
        "Toplama yöntemi ve hukuki sebep",
        [
          "Veriler, KODE uygulamasını kullanman sırasında elektronik ortamda otomatik yollarla toplanır.",
          "Veriler KVKK m. 5/2 kapsamında bir sözleşmenin kurulması veya ifası (c), veri sorumlusunun hukuki yükümlülüğü (ç), bir hakkın tesisi, kullanılması veya korunması (e) ve meşru menfaat (f) sebeplerine dayanılarak işlenir."
        ]
      ],
      [
        "Aktarım",
        [
          "Veriler, hizmetin sunulması için altyapı sağlayıcımız Cloudflare'e ve bildirimler için Apple'a aktarılır. Bu sağlayıcıların sunucuları yurt dışında bulunabilir. Aktarımlar KVKK m. 9'a uygun olarak yapılır.",
          "KLIPY ve Spotify gibi isteğe bağlı özellikleri kullandığında cihazın bu hizmetlere doğrudan bağlanır. Ayrıntılar Gizlilik Politikası'ndadır.",
          "Yetkili kamu kurum ve kuruluşlarına yalnızca hukuken zorunlu olduğunda bilgi verilir. Uçtan uca şifreli içerikleri çözemeyiz."
        ]
      ],
      [
        "Saklama süresi",
        [
          "Veriler, işleme amacının gerektirdiği süre boyunca saklanır. Süreler Gizlilik Politikası'nda yer alır."
        ]
      ],
      [
        "Hakların",
        [
          "KVKK m. 11 uyarınca; kişisel verilerinin işlenip işlenmediğini öğrenme, işlenmişse bilgi talep etme, işlenme amacını ve amacına uygun kullanılıp kullanılmadığını öğrenme, yurt içinde veya yurt dışında aktarıldığı üçüncü kişileri bilme, eksik veya yanlış işlenmişse düzeltilmesini isteme, KVKK m. 7 çerçevesinde silinmesini veya yok edilmesini isteme, düzeltme ve silme işlemlerinin aktarılan üçüncü kişilere bildirilmesini isteme, münhasıran otomatik sistemlerle analiz edilmesi sonucu aleyhine bir sonuç ortaya çıkmasına itiraz etme ve kanuna aykırı işleme nedeniyle zarara uğraman hâlinde zararın giderilmesini talep etme haklarına sahipsin."
        ]
      ],
      [
        "Başvuru",
        [
          "Başvurularını {{email}} adresine veya {{address}} adresine yazılı olarak iletebilirsin. Başvurular en geç 30 gün içinde sonuçlandırılır."
        ]
      ]
    ]
  },
  "/kosullar": {
    "lang": "tr",
    "title": "Kullanım Koşulları",
    "alt": "/en/terms",
    "intro": "Bu koşullar KODE uygulamasının kullanımını düzenler. Hizmet sağlayıcı: {{controller}}. KODE'yi kullanarak bu koşulları kabul etmiş olursun.",
    "sections": [
      [
        "Sıfır tolerans",
        [
          "KODE'de uygunsuz içeriğe ve kötüye kullanan kullanıcılara sıfır tolerans uygulanır.",
          "Taciz, tehdit, nefret söylemi, şiddet, cinsel istismar içeriği, yasa dışı içerik, spam, dolandırıcılık ve başkalarının haklarını ihlal eden paylaşımlar yasaktır.",
          "Şikayetleri 24 saat içinde inceleriz. Kuralları ihlal eden içerik kaldırılır ve ihlal eden kullanıcının hesabı kapatılır."
        ]
      ],
      [
        "Şikayet ve engelleme",
        [
          "Gönderi ve hikâyelerin menüsünden Şikayet et ve Engelle seçeneklerini kullanabilirsin. Bir kişiyi sohbetinden de bildirebilir ve engelleyebilirsin.",
          "Uygunsuz davranışları {{email}} adresine de bildirebilirsin."
        ]
      ],
      [
        "Hesabın",
        [
          "KODE'yi kullanmak için en az 13 yaşında olmalısın. Bulunduğun yerde daha yüksek bir yaş sınırı varsa o sınır geçerlidir.",
          "Parolanı ve cihazını korumak senin sorumluluğundadır. Parolanı kaybedersen hesabını geri getiremeyebiliriz."
        ]
      ],
      [
        "İçeriğin",
        [
          "Paylaştığın içeriğin hakları sende kalır. İçeriği paylaşmaya hakkın olduğunu kabul edersin. KODE World'de paylaştığın içerik herkese açıktır."
        ]
      ],
      [
        "Yasak kullanımlar",
        [
          "Hizmeti bozmak, güvenlik önlemlerini aşmaya çalışmak, başkası gibi davranmak veya hizmeti yasa dışı amaçlarla kullanmak yasaktır."
        ]
      ],
      [
        "Spark",
        [
          "Spark uygulama içinde kazanılan sanal bir puandır. Para değeri yoktur ve paraya çevrilemez."
        ]
      ],
      [
        "Üçüncü taraf hizmetler",
        [
          "KLIPY ve Spotify gibi hizmetler kendi koşullarına tabidir. KODE bu hizmetlerin resmi uygulaması değildir."
        ]
      ],
      [
        "Hizmet",
        [
          "KODE olduğu gibi sunulur. Özellikler değişebilir veya hizmet kesintiye uğrayabilir. KODE acil durum aramaları için kullanılmamalıdır."
        ]
      ],
      [
        "Sona erdirme",
        [
          "Hesabını istediğin zaman Ayarlar > Hesabı imha et ile silebilirsin."
        ]
      ],
      [
        "Uygulanacak hukuk",
        [
          "Bu koşullar Türkiye Cumhuriyeti hukukuna tabidir. Tüketici olarak sahip olduğun zorunlu haklar saklıdır."
        ]
      ],
      [
        "İletişim",
        [
          "{{email}}"
        ]
      ]
    ]
  },
  "/en/privacy": {
    "lang": "en",
    "title": "Privacy Policy",
    "alt": "/gizlilik",
    "intro": "KODE is an end-to-end encrypted messaging app. This policy explains what data is processed when you use KODE, where it is stored and how you can delete it. Data controller: {{controller}}.",
    "sections": [
      [
        "In short",
        [
          "Your private messages, group and Alan chats, friends-feed posts and friend stories are encrypted on your device. Our servers cannot read their content.",
          "We do not ask for a phone number or email address. We do not access your address book. We use no ads, tracking or third-party analytics. We do not sell personal data."
        ]
      ],
      [
        "Account information",
        [
          "When you create an account we store your KODE name, nickname, an identity hash, public keys, an inbox identifier, a hash of a verifier derived from your password on your device, and a key bundle encrypted with your password. Your password never leaves your device.",
          "If you optionally name the account that invited you, that is stored too.",
          "You can turn off being found by your KODE name in Settings."
        ]
      ],
      [
        "Messages and calls",
        [
          "Messages travel as encrypted envelopes. Envelopes waiting for delivery are kept for at most 24 hours and deleted once received.",
          "Group and Alan memberships are kept on the server as identity hashes for delivery and cleanup. Invite cards are stored briefly.",
          "Voice and video calls are encrypted. Cloudflare TURN and SFU infrastructure may be used to connect. With a direct peer-to-peer connection the other party can see your IP address.",
          "Your online status is relayed in real time to people you are connected with."
        ]
      ],
      [
        "Feed, stories and KODE World",
        [
          "Friends-feed posts and stories are stored encrypted. The server only knows the content type, the author's identity hash and the expiry time. Stories expire after 12 hours and posts after 24 hours.",
          "KODE World stories are public and not encrypted. The image, caption and display name are shown to other KODE users for 12 hours.",
          "Spark (like) records, quest progress, level, Alan and call durations and your Spark store inventory are stored against your account's identity hash."
        ]
      ],
      [
        "Reports and blocking",
        [
          "When you report content or a user, we record the reported item or account, the reporter's identity hash and the reason you chose. Encrypted friend content itself is not sent to the server in readable form.",
          "Accounts you block are stored to filter notifications and content."
        ]
      ],
      [
        "Notifications",
        [
          "If you allow notifications, we store the push and call tokens Apple issues to your device and your notification preferences. Notifications go through Apple Push Notification service and carry no message content."
        ]
      ],
      [
        "Encrypted backup",
        [
          "So you can restore your account on another device, a backup of your app data encrypted on your device is kept on the server. The server cannot read it."
        ]
      ],
      [
        "Third-party services",
        [
          "Cloudflare: our servers, storage and call infrastructure run on Cloudflare. Cloudflare processes your IP address when you connect.",
          "Apple: notifications and app distribution are handled by Apple.",
          "KLIPY: when you search for or view a GIF, your device connects directly to KLIPY. Your IP address, search term and the GIF viewed are sent to KLIPY. KLIPY's own privacy policy applies.",
          "Spotify: if you connect Spotify, the app only reads the currently playing track. Spotify access tokens stay in your device's keychain. Track info is sent end-to-end encrypted to the people you choose. Album artwork is requested directly from Spotify. You can disconnect at any time in Music settings.",
          "Apple Music: if selected, the track playing on your device is read and shared encrypted in the same way.",
          "If you share a music link, our server passes that link to the relevant service (Spotify, YouTube or Apple Music) to fetch its title.",
          "If link previews are on, your device contacts the website you link to in order to fetch a preview. Video cards in chats load from the relevant video provider."
        ]
      ],
      [
        "Device permissions",
        [
          "Camera, microphone, photos, Face ID, local network and Apple Music permissions are requested only when you use the related feature. Face ID data never leaves your device. Location data is removed from photos you send."
        ]
      ],
      [
        "Technical data",
        [
          "Your IP address is processed transiently to limit abuse and to check that the service is used from Türkiye. Our server code keeps no request or message logs."
        ]
      ],
      [
        "Retention and deletion",
        [
          "Account information and the encrypted backup are kept until you delete your account.",
          "You can delete your account with Settings > Hesabı imha et (Destroy account). Your account record, push tokens, pending messages, encrypted backup, feed and KODE World content and group memberships are deleted, and data on your device is wiped. A deleted KODE name is held for 30 days.",
          "Quest, Spark, report and block records are not currently deleted automatically with the account. You can write to us to have them deleted.",
          "Signing out wipes data on your device and keeps your encrypted backup on the server."
        ]
      ],
      [
        "Your rights and contact",
        [
          "Your data protection rights are described in the KVKK Privacy Notice. Questions: {{email}}."
        ]
      ],
      [
        "Changes",
        [
          "This policy may be updated. The current version is always published on this page."
        ]
      ]
    ]
  },
  "/en/kvkk": {
    "lang": "en",
    "title": "KVKK Privacy Notice",
    "alt": "/kvkk",
    "intro": "Under Article 10 of the Turkish Personal Data Protection Law No. 6698 (KVKK), this notice informs you about the personal data processed when you use KODE.",
    "sections": [
      [
        "Data controller",
        [
          "Data controller: {{controller}}",
          "Address: {{address}}",
          "Contact: {{email}}"
        ]
      ],
      [
        "Personal data processed",
        [
          "Identity and account data: KODE name, nickname, identity hash, public keys.",
          "Security data: password verifier hash, failed sign-in counters, IP address (transient).",
          "Communication and usage data: encrypted message envelopes, group and Alan memberships, push tokens and preferences, encrypted backup.",
          "Visual content: images and captions you share publicly on KODE World. Friends-feed content is processed only in encrypted form.",
          "Interaction data: Spark records, quest progress, store inventory, report and block records."
        ]
      ],
      [
        "Purposes",
        [
          "Creating and managing your account, delivering messages and calls, sending notifications, providing feed and story features, restoring backups, preventing abuse, reviewing reports and meeting legal obligations."
        ]
      ],
      [
        "Collection method and legal basis",
        [
          "Data is collected electronically by automated means while you use the KODE app.",
          "Data is processed under KVKK Art. 5/2 on the grounds of entering into or performing a contract (c), the controller's legal obligation (ç), establishing, exercising or protecting a right (e) and legitimate interest (f)."
        ]
      ],
      [
        "Transfers",
        [
          "Data is transferred to our infrastructure provider Cloudflare and, for notifications, to Apple. Their servers may be outside Türkiye. Transfers are made in line with KVKK Art. 9.",
          "When you use optional features such as KLIPY and Spotify, your device connects to those services directly. Details are in the Privacy Policy.",
          "Information is given to competent public authorities only when legally required. We cannot decrypt end-to-end encrypted content."
        ]
      ],
      [
        "Retention",
        [
          "Data is kept for as long as the processing purpose requires. Periods are listed in the Privacy Policy."
        ]
      ],
      [
        "Your rights",
        [
          "Under KVKK Art. 11 you may learn whether your personal data is processed, request information if it is, learn the purpose and whether it is used accordingly, know the third parties it is transferred to in Türkiye or abroad, request correction of incomplete or inaccurate data, request deletion or destruction under Art. 7, request that corrections and deletions be notified to recipients, object to a result against you arising from exclusively automated analysis, and claim compensation for damage caused by unlawful processing."
        ]
      ],
      [
        "Requests",
        [
          "Send requests to {{email}} or in writing to {{address}}. Requests are answered within 30 days at the latest."
        ]
      ]
    ]
  },
  "/en/terms": {
    "lang": "en",
    "title": "Terms of Use",
    "alt": "/kosullar",
    "intro": "These terms govern your use of the KODE app. Service provider: {{controller}}. By using KODE you accept these terms.",
    "sections": [
      [
        "Zero tolerance",
        [
          "KODE has zero tolerance for objectionable content and abusive users.",
          "Harassment, threats, hate speech, violence, sexual abuse material, illegal content, spam, fraud and content that infringes others' rights are prohibited.",
          "We review reports within 24 hours. Content that breaks these rules is removed and the offending user's account is terminated."
        ]
      ],
      [
        "Reporting and blocking",
        [
          "Use Şikayet et (Report) and Engelle (Block) in the menu of posts and stories. You can also report and block a person from their chat.",
          "You can also report inappropriate behaviour to {{email}}."
        ]
      ],
      [
        "Your account",
        [
          "You must be at least 13 to use KODE. If a higher age applies where you live, that age applies.",
          "You are responsible for protecting your password and device. If you lose your password we may not be able to restore your account."
        ]
      ],
      [
        "Your content",
        [
          "You keep the rights to content you share. You confirm you have the right to share it. Content shared on KODE World is public."
        ]
      ],
      [
        "Prohibited use",
        [
          "You may not disrupt the service, try to bypass security measures, impersonate others or use the service for unlawful purposes."
        ]
      ],
      [
        "Spark",
        [
          "Spark is a virtual point earned inside the app. It has no monetary value and cannot be exchanged for money."
        ]
      ],
      [
        "Third-party services",
        [
          "Services such as KLIPY and Spotify are subject to their own terms. KODE is not an official app of those services."
        ]
      ],
      [
        "Service",
        [
          "KODE is provided as is. Features may change and the service may be interrupted. KODE must not be used for emergency calls."
        ]
      ],
      [
        "Termination",
        [
          "You can delete your account at any time with Settings > Hesabı imha et (Destroy account)."
        ]
      ],
      [
        "Governing law",
        [
          "These terms are governed by the laws of the Republic of Türkiye. Mandatory consumer rights remain unaffected."
        ]
      ],
      [
        "Contact",
        [
          "{{email}}"
        ]
      ]
    ]
  }
};

const NAV: Record<"tr" | "en", Array<[string, string]>> = {
  tr: [["/gizlilik", "Gizlilik"], ["/kvkk", "KVKK"], ["/kosullar", "Koşullar"]],
  en: [["/en/privacy", "Privacy"], ["/en/kvkk", "KVKK"], ["/en/terms", "Terms"]],
};

export function legalPath(pathname: string): string | null {
  const path = pathname.length > 1 ? pathname.replace(/\/+$/, "") : pathname;
  return Object.prototype.hasOwnProperty.call(LEGAL_DOCS, path) ? path : null;
}

function esc(value: string): string {
  return value.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
}

function todo(label: string): string {
  return `<mark class="todo">[TODO: ${label}]</mark>`;
}

function fill(text: string, lang: "tr" | "en"): string {
  const tr = lang === "tr";
  const email = `<a href="mailto:${esc(LEGAL_CONTACT_EMAIL)}">${esc(LEGAL_CONTACT_EMAIL)}</a>`;
  const values: Record<string, string> = {
    email: LEGAL_DRAFT ? `${email} ${todo(tr ? "geçici adres" : "placeholder address")}` : email,
    controller: LEGAL_CONTROLLER_NAME ? esc(LEGAL_CONTROLLER_NAME) : todo(tr ? "veri sorumlusu adı" : "data controller name"),
    address: LEGAL_CONTROLLER_ADDRESS ? esc(LEGAL_CONTROLLER_ADDRESS) : todo(tr ? "veri sorumlusu adresi" : "data controller address"),
  };
  return esc(text).replace(/\{\{(email|controller|address)\}\}/g, (_, key: string) => values[key] ?? "");
}

export function renderLegal(path: string): string | null {
  const doc = LEGAL_DOCS[path];
  if (!doc) return null;
  const tr = doc.lang === "tr";
  const nav = NAV[doc.lang].map(([href, label]) => `<a href="${href}"${href === path ? ' aria-current="page"' : ""}>${label}</a>`).join("");
  const body = doc.sections.map(([heading, paras]) => {
    const inner = paras.length > 2
      ? `<ul>${paras.map((p) => `<li>${fill(p, doc.lang)}</li>`).join("")}</ul>`
      : paras.map((p) => `<p>${fill(p, doc.lang)}</p>`).join("");
    return `<section><h2>${esc(heading)}</h2>${inner}</section>`;
  }).join("\n");
  const draft = LEGAL_DRAFT ? `<p class="draft">${tr ? "Taslak: yer tutucular doldurulmadan yayımlanmamalıdır." : "Draft: placeholders must be filled before publishing."}</p>` : "";
  return `<!doctype html>
<html lang="${doc.lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="dark">
<title>${esc(doc.title)} · KODE</title>
<style>
*{box-sizing:border-box}
body{margin:0;background:#0C0F1B;color:#F5EDE1;font:16px/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif}
main{max-width:720px;margin:0 auto;padding:28px 20px 48px}
header{display:flex;align-items:center;gap:12px;margin-bottom:20px}
.mark{width:40px;height:40px;border-radius:12px 12px 12px 4px;background:linear-gradient(135deg,#FFB36B,#FF7A6B);color:#1E1420;font-weight:800;font-size:22px;display:grid;place-items:center}
.brand{font-weight:800;letter-spacing:.06em}
.lang{margin-left:auto;font-size:14px}
nav{display:flex;gap:8px;flex-wrap:wrap;margin-bottom:24px}
nav a{padding:6px 14px;border:1px solid #343C5C;border-radius:999px;text-decoration:none;color:#A9AFC8;font-size:14px}
nav a[aria-current]{background:#FF7A6B;border-color:#FF7A6B;color:#1E1420;font-weight:700}
h1{font-size:30px;line-height:1.15;margin:0 0 6px}
.date{color:#7D84A3;font-size:13px;margin:0 0 16px}
.draft{border:1px dashed #F5B544;color:#F5B544;border-radius:12px;padding:10px 14px;font-size:14px}
section{background:#151A2C;border:1px solid #343C5C;border-radius:20px 20px 20px 6px;padding:16px 18px;margin:14px 0}
h2{font-size:18px;margin:0 0 8px;color:#FFB36B}
p,li{color:#D9D3CC}
p{margin:0 0 8px}
p:last-child{margin-bottom:0}
ul{margin:0;padding-left:20px}
li{margin-bottom:6px}
a{color:#FF7A6B}
.todo{background:#F5B544;color:#1E1420;border-radius:4px;padding:0 4px;font-size:.85em;font-weight:700}
footer{margin-top:28px;color:#7D84A3;font-size:13px;text-align:center}
</style>
</head>
<body><main>
<header><span class="mark">K</span><span class="brand">KODE</span><a class="lang" href="${doc.alt}">${tr ? "English" : "Türkçe"}</a></header>
<nav>${nav}</nav>
<h1>${esc(doc.title)}</h1>
<p class="date">${tr ? "Son güncelleme" : "Last updated"}: ${LEGAL_UPDATED}</p>
${draft}
<p>${fill(doc.intro, doc.lang)}</p>
${body}
<footer>KODE</footer>
</main></body>
</html>`;
}
