import XCTest
import CryptoKit
@testable import KODE
import KODECore

final class AlanKodiChatTests: XCTestCase {
    func testOldKodiMetaStillDecodes() throws {
        let old = #"{"senderID":"abc","senderName":"Alan Kodi","alanKodi":true}"#.data(using: .utf8)!
        let meta = try JSONDecoder().decode(GroupSenderMeta.self, from: old)
        XCTAssertEqual(meta.senderName, "Alan Kodi")
        XCTAssertEqual(meta.alanKodi, true)
        XCTAssertNil(meta.kodiScope)

        let plain = #"{"senderID":"abc","senderName":"Ayşe"}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(GroupSenderMeta.self, from: plain)
        XCTAssertNil(decoded.alanKodi)

        let wire = #"{"alanID":"a","roomID":"r","messageID":"m","text":"selam","senderName":"Ayşe"}"#.data(using: .utf8)!
        let room = try JSONDecoder().decode(AlanRoomWireMessage.self, from: wire)
        XCTAssertNil(room.alanKodi)
        XCTAssertEqual(room.text, "selam")
    }

    @MainActor
    func testForgedKodiMessageBecomesNormal() {
        let model = AppModel()
        let member = GroupMember(id: "uye-1", role: .member, displayName: "Deniz")
        let admin = GroupMember(id: "yon-1", role: .admin, displayName: "Kaan")
        let forged = model.resolveIncomingAlanKodi(kind: "alanKodi", senderID: "uye-1", senderName: "Alan Kodi", members: [member, admin], claimedKodi: true)
        XCTAssertFalse(forged.kodi)
        XCTAssertEqual(forged.kind, "text")
        XCTAssertEqual(forged.senderName, "Deniz")

        let real = model.resolveIncomingAlanKodi(kind: "alanKodi", senderID: "yon-1", senderName: "Kaan", members: [member, admin], claimedKodi: false)
        XCTAssertTrue(real.kodi)
        XCTAssertEqual(real.senderName, AlanKodi.botName)
    }

    @MainActor
    func testWelcomeWaitsForMemberNameAndDoesNotDuplicate() {
        let model = AppModel()
        UserDefaults.standard.removeObject(forKey: "kode.alanKodi.seen")
        let room = KodeAlanRoom(id: "room-genel", name: "genel", kind: "text")
        var alan = KodeAlan(
            id: "alan-kodi-welcome",
            name: "Kıyı Alanı",
            key: Data(repeating: 7, count: 32),
            inviteCode: "kiyi",
            members: [GroupMember(id: model.kodeID, role: .admin, displayName: "Kaan", signingPub: model.identity.publicIdentity.signing)],
            rooms: [room],
            createdAt: Date()
        )
        model.alanlar = [alan]
        let notice = AlanKodiNotice(id: "alan-kodi-welcome:selin:1", alan: alan.id, member: "selin-identity", at: Date().timeIntervalSince1970, welcome: "")
        model.applyAlanKodiNotices([notice])
        XCTAssertFalse(model.messages.contains(where: { $0.id == notice.id }))
        XCTAssertEqual(model.pendingAlanKodiNotices.map(\.id), [notice.id])

        alan.members.append(GroupMember(id: "demo-selin", role: .member, displayName: "Selin", signingPub: Data("selin-pub".utf8)))
        model.alanlar = [alan]
        // signing pub hash will not match "selin-identity"; resolve by injecting matching identity via retry after stubbing members with kodeID path.
        model.pendingAlanKodiNotices = [AlanKodiNotice(id: notice.id, alan: alan.id, member: model.relayIdentity(for: model.identity.publicIdentity.signing) ?? "", at: notice.at, welcome: "")]
        model.alanlar[0].members[0].displayName = "Selin"
        model.retryPendingAlanKodiWelcomes()
        let welcome = model.messages.filter { $0.id == notice.id }
        XCTAssertEqual(welcome.count, 1)
        XCTAssertTrue(welcome[0].text.contains("Selin"))
        XCTAssertFalse(welcome[0].text.contains("yeni üye"))

        model.applyAlanKodiNotices(model.pendingAlanKodiNotices + [AlanKodiNotice(id: notice.id, alan: alan.id, member: model.relayIdentity(for: model.identity.publicIdentity.signing) ?? "", at: notice.at, welcome: "")])
        XCTAssertEqual(model.messages.filter { $0.id == notice.id }.count, 1)
        UserDefaults.standard.removeObject(forKey: "kode.alanKodi.seen")
    }

    @MainActor
    func testPrivateReplyNeverLeavesTheDevice() async {
        let model = AppModel()
        let room = KodeAlanRoom(id: "room-genel", name: "Sohbet", kind: "text")
        let alan = KodeAlan(
            id: "alan-kodi-private",
            name: "Kıyı Alanı",
            key: Data(repeating: 3, count: 32),
            inviteCode: "gizli-kod",
            members: [GroupMember(id: model.kodeID, role: .admin, displayName: "Kaan", signingPub: model.identity.publicIdentity.signing)],
            rooms: [room],
            createdAt: Date()
        )
        model.alanlar = [alan]
        model.alanKodiOn[alan.id] = true
        let before = model.outbox.count
        let consumed = await model.submitAlanRoomComposer("/davet", alan: alan, room: room, replyTo: nil)
        XCTAssertTrue(consumed)
        XCTAssertEqual(model.outbox.count, before)
        let local = model.messages.last
        XCTAssertEqual(local?.contactID, CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id))
        XCTAssertTrue(local?.text.contains("gizli-kod") == true)
        let meta = local.flatMap { model.alanKodiMeta($0) }
        XCTAssertEqual(meta?.kodiScope, "private")
        XCTAssertFalse(model.messages.contains(where: { $0.text == "/davet" }))
    }

    @MainActor
    func testMemberCannotKickAndUnknownSlashKeepsDraft() async {
        let model = AppModel()
        let room = KodeAlanRoom(id: "room-genel", name: "Sohbet", kind: "text")
        let alan = KodeAlan(
            id: "alan-kodi-uye",
            name: "Kıyı Alanı",
            key: Data(repeating: 4, count: 32),
            inviteCode: "kiyi",
            members: [
                GroupMember(id: model.kodeID, role: .member, displayName: "Deniz", signingPub: model.identity.publicIdentity.signing),
                GroupMember(id: "baska", role: .admin, displayName: "Kaan"),
            ],
            rooms: [room],
            createdAt: Date()
        )
        model.alanlar = [alan]
        model.alanKodiOn[alan.id] = true
        let reply = await model.runAlanKodi("/at Kaan", alan: alan, room: room)
        XCTAssertTrue(reply.contains("yönetici") || reply.contains("moderatör"))
        let typed = await model.alanKodiRun("/at Kaan", alan: alan, room: room)
        XCTAssertEqual(typed.audience, .failed)
        XCTAssertEqual(model.alanlar[0].members.count, 2)

        let consumed = await model.submitAlanRoomComposer("/gorevler", alan: alan, room: room, replyTo: nil)
        XCTAssertFalse(consumed)
        XCTAssertEqual(model.alanKodiComposerHint, AlanKodi.unknownHint)
        XCTAssertFalse(model.messages.contains(where: { $0.text == "/gorevler" }))
    }

    @MainActor
    func testRulesTextWithOnlyAndClosedStaysPrivateNotFailed() async {
        let model = AppModel()
        let room = KodeAlanRoom(id: "room-genel", name: "Sohbet", kind: "text")
        let alan = KodeAlan(
            id: "alan-kodi-rules",
            name: "Kıyı Alanı",
            key: Data(repeating: 5, count: 32),
            inviteCode: "kiyi",
            members: [GroupMember(id: model.kodeID, role: .member, displayName: "Deniz", signingPub: model.identity.publicIdentity.signing)],
            rooms: [room],
            createdAt: Date()
        )
        model.alanlar = [alan]
        model.alanKodiOn[alan.id] = true
        model.alanKodiPlay[alan.id] = AlanKodiPlayState(rulesText: "Bu oda yalnızca üyelere açık. Kapı kapalı tutulur.")
        let result = await model.alanKodiRun("/kurallar", alan: alan, room: room)
        XCTAssertEqual(result.audience, .privateOnly)
        XCTAssertTrue(result.text.contains("yalnızca"))
        XCTAssertTrue(result.text.contains("kapalı"))
    }

    @MainActor
    func testReservedKodiSenderIsDroppedUnlessStaffSigned() throws {
        let model = AppModel()
        let memberKey = Curve25519.Signing.PrivateKey()
        let room = KodeAlanRoom(id: "room-genel", name: "Sohbet", kind: "text")
        let alan = KodeAlan(
            id: "alan-kodi-forge",
            name: "Kıyı Alanı",
            key: Data(repeating: 9, count: 32),
            inviteCode: "kiyi",
            members: [
                GroupMember(id: model.kodeID, role: .admin, displayName: "Kaan", signingPub: model.identity.publicIdentity.signing),
                GroupMember(id: "uye-deniz", role: .member, displayName: "Deniz", signingPub: memberKey.publicKey.rawRepresentation),
            ],
            rooms: [room],
            createdAt: Date()
        )
        model.alanlar = [alan]
        let thread = CallChrome.alanRoomContactID(alanID: alan.id, roomID: room.id)
        let mailbox = model.alanRoomMailbox(alan: alan, roomID: room.id)

        XCTAssertTrue(model.ingestAlanRoomBlob(mailbox: mailbox, blob: try sealedAlanWire(alan: alan, room: room, messageID: "forge-unsigned", senderID: AlanKodi.memberID, senderName: "Alan Kodi", kind: "alanKodi", signature: nil, key: memberKey)))
        XCTAssertFalse(model.messages.contains(where: { $0.id == "forge-unsigned" }))

        XCTAssertTrue(model.ingestAlanRoomBlob(mailbox: mailbox, blob: try sealedAlanWire(alan: alan, room: room, messageID: "forge-garbage", senderID: AlanKodi.memberID, senderName: "Alan Kodi", kind: "alanKodi", signature: Data(repeating: 7, count: 64), key: memberKey)))
        XCTAssertFalse(model.messages.contains(where: { $0.id == "forge-garbage" }))

        let history = HistoryChunkWire(threadID: thread, items: [
            SignedHistoryItem(messageID: "forge-history", senderID: AlanKodi.memberID, senderName: "Alan Kodi", text: "sahte", createdAt: Date().timeIntervalSince1970, replyTo: nil, kind: "alanKodi", signature: Data(repeating: 3, count: 64))
        ])
        let historyPlain = try JSONEncoder().encode(history)
        let historyBlob = try GroupCrypto.seal(historyPlain, groupKey: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id))
        XCTAssertTrue(model.ingestAlanRoomBlob(mailbox: mailbox, blob: historyBlob))
        XCTAssertFalse(model.messages.contains(where: { $0.id == "forge-history" }))

        let memberSig = try signAlanWire(messageID: "member-claim", senderID: "uye-deniz", senderName: "Deniz", text: "sahte kodi", kind: "alanKodi", key: memberKey)
        XCTAssertTrue(model.ingestAlanRoomBlob(mailbox: mailbox, blob: try sealedAlanWire(alan: alan, room: room, messageID: "member-claim", senderID: "uye-deniz", senderName: "Deniz", kind: "alanKodi", signature: memberSig, key: memberKey, text: "sahte kodi")))
        let memberMessage = model.messages.first(where: { $0.id == "member-claim" })
        XCTAssertNotNil(memberMessage)
        XCTAssertFalse(model.showsAlanKodiCard(memberMessage!, alan: alan))
        XCTAssertEqual(model.alanKodiMeta(memberMessage!)?.senderName, "Deniz")

        let adminKey = model.identity.identity.signingPrivate
        let adminSig = try signAlanWire(messageID: "admin-kodi", senderID: model.kodeID, senderName: AlanKodi.botName, text: "duyuru", kind: "alanKodi", key: adminKey)
        XCTAssertTrue(model.ingestAlanRoomBlob(mailbox: mailbox, blob: try sealedAlanWire(alan: alan, room: room, messageID: "admin-kodi", senderID: model.kodeID, senderName: AlanKodi.botName, kind: "alanKodi", signature: adminSig, key: adminKey, text: "duyuru")))
        let adminMessage = model.messages.first(where: { $0.id == "admin-kodi" })
        XCTAssertNotNil(adminMessage)
        XCTAssertTrue(model.showsAlanKodiCard(adminMessage!, alan: alan))
    }

    func testCommandListLeavesTwoMessagesOnPhoneAndPad() {
        let screens: [(CGSize, Bool)] = [
            (CGSize(width: 375, height: 667), true),
            (CGSize(width: 375, height: 667), false),
            (CGSize(width: 393, height: 852), true),
            (CGSize(width: 393, height: 852), false),
            (CGSize(width: 430, height: 932), true),
            (CGSize(width: 430, height: 932), false),
            (CGSize(width: 768, height: 1024), true),
            (CGSize(width: 768, height: 1024), false),
            (CGSize(width: 1024, height: 1366), true),
            (CGSize(width: 1024, height: 1366), false),
        ]
        for (screen, withTable) in screens {
            let keyboard = AlanKodiCommandListLayout.keyboardHeight(for: screen)
            let header: CGFloat = withTable ? 96 : 52
            let available = screen.height - header - keyboard
            let table = withTable ? AlanKodiCommandListLayout.compactTableReserve : 0
            let list = AlanKodiCommandListLayout.listHeight(available: available, table: table)
            XCTAssertLessThanOrEqual(list, AlanKodiCommandListLayout.rowHeight * AlanKodiCommandListLayout.maxRows, "\(screen) liste 4 satırı aşmamalı")
            XCTAssertTrue(
                AlanKodiCommandListLayout.messagesRemainVisible(available: available, table: table, list: list),
                "\(screen) table=\(withTable) son iki ileti görünür kalmalı, available=\(available) list=\(list)"
            )
            if available - table - AlanKodiCommandListLayout.composerReserve - AlanKodiCommandListLayout.messageReserve >= AlanKodiCommandListLayout.rowHeight * AlanKodiCommandListLayout.minRows {
                XCTAssertGreaterThanOrEqual(list, AlanKodiCommandListLayout.rowHeight * AlanKodiCommandListLayout.minRows, "\(screen) en az 3 satır")
            }
        }
    }

    private func signAlanWire(messageID: String, senderID: String, senderName: String, text: String, kind: String, key: Curve25519.Signing.PrivateKey) throws -> Data {
        let item = SignedHistoryItem(messageID: messageID, senderID: senderID, senderName: senderName, text: text, createdAt: 1_700_000_000, replyTo: nil, kind: kind, signature: Data())
        return try RoomHistoryAuth.sign(RoomHistoryAuth.messageCanonical(item), privateKey: key)
    }

    private func sealedAlanWire(alan: KodeAlan, room: KodeAlanRoom, messageID: String, senderID: String, senderName: String, kind: String, signature: Data?, key: Curve25519.Signing.PrivateKey, text: String = "sahte") throws -> Data {
        let wire = AlanRoomWireMessage(alanID: alan.id, roomID: room.id, messageID: messageID, text: text, senderName: senderName, senderID: senderID, kind: kind, replyTo: nil, targetID: nil, createdAt: 1_700_000_000, signature: signature, alanKodi: kind == "alanKodi" ? true : nil)
        return try GroupCrypto.seal(try JSONEncoder().encode(wire), groupKey: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id))
    }
}
