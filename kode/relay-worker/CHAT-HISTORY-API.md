# KODE sohbet geçmişi API

Sunucu yalnızca şifreli kayıt tutar. `cipher` base64 AES-GCM kutusudur. Düz metin, arama dizini ve bildirim önizlemesi röleye yazılmaz.

Tüm uçlar imzalıdır: `X-KODE-Key`, `X-KODE-Ts`, `X-KODE-Nonce`, `X-KODE-Sig`.

## Konuşma kimliği

- Doğrudan sohbet: iki röle kimliği sıralanır, `d:{küçük}_{büyük}`.
- Grup: `g:{circleId}`.
- Alan odası: `a:{alanId}:{roomId}`.

## Uçlar

| Uç | Gövde | Sonuç |
| --- | --- | --- |
| `POST /v1/chat/send` | `conversation`, `clientId`, `kind`, `cipher`, isteğe bağlı `replyTo`, `targetId` | `{ ok, duplicate, message }` |
| `POST /v1/chat/history` | `conversation`, `beforeSeq?`, `limit?` (en fazla 50) | `{ ok, messages, pins, hasMore }` yeniden eskiye |
| `POST /v1/chat/catchup` | `conversation`, `afterSeq`, `limit?` | `{ ok, messages, pins, hasMore }` eskiden yeniye |
| `POST /v1/chat/edit` | `conversation`, `id`, `cipher` | yalnız yazar |
| `POST /v1/chat/delete` | `conversation`, `id` | yazar; grup veya Alan'da yönetici/moderatör de silebilir |
| `POST /v1/chat/pin` | `conversation`, `id` | en fazla 3 sabitleme |
| `POST /v1/chat/unpin` | `conversation`, `id` | üye |
| `POST /v1/chat/conversations` | `{}` | `{ ok, conversations }` |

`message`: `id`, `clientId`, `seq`, `senderIdentity`, `kind`, `cipher`, `replyTo`, `targetId`, `createdAt`, `editedAt`, `deleted`.

Silinen kaydın `cipher` alanı boşalır, satır kalır.

Bir konuşmada en fazla 8000 canlı kayıt durur. Aşımda en eski kayıt silinmiş sayılır.

## Yetki

- Doğrudan sohbette yalnız iki kimlik okur ve yazar.
- Grup ve Alan'da çağıranın o an üye olması gerekir. Sonradan katılan geçmişi okuyabilir. Ayrılan üye okuyamaz.

## Ek

`POST /v1/chat/attach/put` `{ conversation, b }` en fazla 8 MB şifreli bayt. `CHAT_BUCKET` yoksa 503.
`POST /v1/chat/attach/get` aynı üyelik denetiminden sonra baytı döner.

## Bildirim

`POST /v1/push/notify` isteğe bağlı `previewCipher` alır. Bu alan varsa APNs gövdesine `mutable-content: 1` ve `kodeCipher` eklenir. Röle önizlemeyi açmaz. Çözülemezse cihaz genel metni gösterir.
