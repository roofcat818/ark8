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
    func testOnlyAdminCanInviteAlanKodi() {
        let model = AppModel()
        model.disableVaultWritesForUnitTests()
        model.messages = []
        clearAlanKodiInviteDefaults(alanID: "alan-kodi-invite-perm")
        let room = KodeAlanRoom(id: "room-genel", name: "genel", kind: "text")
        var alan = KodeAlan(
            id: "alan-kodi-invite-perm",
            name: "Kıyı Alanı",
            key: Data(repeating: 2, count: 32),
            inviteCode: "kiyi",
            members: [GroupMember(id: model.kodeID, role: .member, displayName: "Deniz", signingPub: model.identity.publicIdentity.signing)],
            rooms: [room],
            createdAt: Date()
        )
        model.alanlar = [alan]
        XCTAssertFalse(model.canInviteAlanKodi(alan))
        model.inviteAlanKodi(alan)
        XCTAssertFalse(model.alanKodiEnabled(alan.id))
        XCTAssertTrue(model.alanKodiIntroCards(alanID: alan.id).isEmpty)

        alan.members = [GroupMember(id: model.kodeID, role: .moderator, displayName: "Deniz", signingPub: model.identity.publicIdentity.signing)]
        model.alanlar = [alan]
        XCTAssertFalse(model.canInviteAlanKodi(alan))
        model.inviteAlanKodi(alan)
        XCTAssertFalse(model.alanKodiEnabled(alan.id))

        alan.members = [GroupMember(id: model.kodeID, role: .admin, displayName: "Kaan", signingPub: model.identity.publicIdentity.signing)]
        model.alanlar = [alan]
        XCTAssertTrue(model.canInviteAlanKodi(alan))
        model.inviteAlanKodi(alan)
        XCTAssertTrue(model.alanKodiEnabled(alan.id))
        XCTAssertEqual(model.alanKodiIntroCards(alanID: alan.id).count, 1)
        clearAlanKodiInviteDefaults(alanID: alan.id)
    }

    @MainActor
    func testDuplicateAlanKodiInviteDoesNotJoinTwice() {
        let model = AppModel()
        let alan = makeInviteAlan(model: model, id: "alan-kodi-invite-dup")
        clearAlanKodiInviteDefaults(alanID: alan.id)
        model.alanlar = [alan]
        model.inviteAlanKodi(alan)
        model.inviteAlanKodi(alan)
        model.setAlanKodiEnabled(alan, on: true)
        XCTAssertTrue(model.alanKodiEnabled(alan.id))
        XCTAssertEqual(model.alanKodiIntroCards(alanID: alan.id).count, 1)
        clearAlanKodiInviteDefaults(alanID: alan.id)
    }

    @MainActor
    func testAlanKodiIntroCardIsPostedOncePerJoin() {
        let model = AppModel()
        let alan = makeInviteAlan(model: model, id: "alan-kodi-invite-intro")
        clearAlanKodiInviteDefaults(alanID: alan.id)
        model.alanlar = [alan]
        model.inviteAlanKodi(alan)
        let first = model.alanKodiIntroCards(alanID: alan.id)
        XCTAssertEqual(first.count, 1)
        XCTAssertEqual(first[0].id, AlanKodi.introMessageID(alanID: alan.id, join: 1))
        XCTAssertTrue(first[0].text.contains("Alan Kodi"))
        XCTAssertEqual(model.alanKodiMeta(first[0])?.kodiScope, "intro")

        model.applyAlanKodiSet(alan, on: true, welcome: nil)
        model.applyAlanKodiNotices([])
        XCTAssertEqual(model.alanKodiIntroCards(alanID: alan.id).count, 1)

        let relaunched = AppModel()
        relaunched.alanlar = [alan]
        relaunched.messages = model.messages
        relaunched.alanKodiOn = model.alanKodiOn
        relaunched.applyAlanKodiSet(alan, on: true, welcome: nil)
        XCTAssertEqual(relaunched.alanKodiIntroCards(alanID: alan.id).count, 1)
        clearAlanKodiInviteDefaults(alanID: alan.id)
    }

    @MainActor
    func testAlanKodiReinviteAfterRemovalPostsANewIntro() {
        let model = AppModel()
        let alan = makeInviteAlan(model: model, id: "alan-kodi-invite-rejoin")
        clearAlanKodiInviteDefaults(alanID: alan.id)
        model.alanlar = [alan]
        model.inviteAlanKodi(alan)
        XCTAssertEqual(model.alanKodiIntroCards(alanID: alan.id).count, 1)

        model.alanKodiOn[alan.id] = false
        model.inviteAlanKodi(alan)
        let cards = model.alanKodiIntroCards(alanID: alan.id)
        XCTAssertEqual(cards.count, 2)
        XCTAssertEqual(Set(cards.map(\.id)), [
            AlanKodi.introMessageID(alanID: alan.id, join: 1),
            AlanKodi.introMessageID(alanID: alan.id, join: 2),
        ])
        clearAlanKodiInviteDefaults(alanID: alan.id)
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
        XCTAssertEqual(AlanKodiCommandListLayout.listHeight(available: 120, table: 72), 0)
        XCTAssertTrue(AlanKodiCommandListLayout.messagesRemainVisible(available: 280, table: 72, list: 0))
    }

    @MainActor
    func testAlanLightningAddressingFreshnessAndGuards() throws {
        let model = AppModel()
        let senderKey = Curve25519.Signing.PrivateKey()
        let room = KodeAlanRoom(id: "room-genel", name: "Sohbet", kind: "text")
        let alan = KodeAlan(
            id: "alan-lightning",
            name: "Kıyı",
            key: Data(repeating: 4, count: 32),
            inviteCode: "kiyi",
            members: [
                GroupMember(id: model.kodeID, role: .admin, displayName: "Kaan", signingPub: model.identity.publicIdentity.signing),
                GroupMember(id: "uye-deniz", role: .member, displayName: "Deniz", signingPub: senderKey.publicKey.rawRepresentation),
            ],
            rooms: [room],
            createdAt: Date()
        )
        model.alanlar = [alan]
        model.settings.nudgeEnabled = true
        UserDefaults.standard.removeObject(forKey: "kode.alanLightning.played")
        let me = model.localCallIdentity
        let senderIdentity = model.relayIdentity(for: senderKey.publicKey.rawRepresentation) ?? "deniz"
        model.demoRoomOccupancy[model.alanRoomKey(alanID: alan.id, roomID: room.id)] = RosterSummary(room: room.id, count: 2, cameras: 0, identities: [me, senderIdentity])
        let mailbox = model.alanRoomMailbox(alan: alan, roomID: room.id)
        let now = Date().timeIntervalSince1970

        func ingest(id: String, targets: [String], created: Double, signature: Data?, lightningSig: Data?, senderID: String = "uye-deniz", senderName: String = "Deniz") throws {
            let text = "Deniz masaya Lightning gönderdi"
            let item = SignedHistoryItem(messageID: id, senderID: senderID, senderName: senderName, text: text, createdAt: created, replyTo: nil, kind: "alanLightning", signature: Data())
            let sig: Data
            if let signature { sig = signature } else { sig = try RoomHistoryAuth.sign(RoomHistoryAuth.messageCanonical(item, targetID: nil), privateKey: senderKey) }
            let targetSig: Data
            if let lightningSig { targetSig = lightningSig } else { targetSig = try RoomHistoryAuth.sign(AppModel.alanLightningCanonical(messageID: id, targets: targets), privateKey: senderKey) }
            let wire = AlanRoomWireMessage(alanID: alan.id, roomID: room.id, messageID: id, text: text, senderName: senderName, senderID: senderID, kind: "alanLightning", createdAt: created, signature: sig, lightningTo: targets, lightningSig: targetSig)
            let blob = try GroupCrypto.seal(try JSONEncoder().encode(wire), groupKey: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id))
            XCTAssertTrue(model.ingestAlanRoomBlob(mailbox: mailbox, blob: blob))
        }

        try ingest(id: "hit", targets: [me], created: now, signature: nil, lightningSig: nil)
        XCTAssertEqual(model.messages.filter { $0.id == "hit" }.count, 1)
        XCTAssertNotNil(model.nudgeBurst)

        model.nudgeBurst = nil
        try ingest(id: "miss", targets: ["someone-else"], created: now, signature: nil, lightningSig: nil)
        XCTAssertEqual(model.messages.filter { $0.id == "miss" }.count, 1)
        XCTAssertNil(model.nudgeBurst)

        try ingest(id: "stale", targets: [me], created: now - 120, signature: nil, lightningSig: nil)
        XCTAssertEqual(model.messages.filter { $0.id == "stale" }.count, 1)
        XCTAssertNil(model.nudgeBurst)

        try ingest(id: "hit", targets: [me], created: now, signature: nil, lightningSig: nil)
        XCTAssertEqual(model.messages.filter { $0.id == "hit" }.count, 1)
        XCTAssertNil(model.nudgeBurst)

        try ingest(id: "stranger", targets: [me], created: now, signature: Data(repeating: 1, count: 64), lightningSig: Data(repeating: 2, count: 64), senderID: "yabanci")
        XCTAssertFalse(model.messages.contains(where: { $0.id == "stranger" }))

        try ingest(id: "badsig", targets: [me], created: now, signature: Data(repeating: 9, count: 64), lightningSig: nil)
        XCTAssertFalse(model.messages.contains(where: { $0.id == "badsig" }))

        let tampered = try RoomHistoryAuth.sign(AppModel.alanLightningCanonical(messageID: "tamper", targets: [me]), privateKey: senderKey)
        try ingest(id: "tamper", targets: ["someone-else"], created: now, signature: nil, lightningSig: tampered)
        XCTAssertFalse(model.messages.contains(where: { $0.id == "tamper" }))

        model.settings.nudgeEnabled = false
        try ingest(id: "perm", targets: [me], created: now, signature: nil, lightningSig: nil)
        XCTAssertEqual(model.messages.filter { $0.id == "perm" }.count, 1)
        XCTAssertNil(model.nudgeBurst)

        model.settings.nudgeEnabled = true
        model.nudgeSentAt["alan-lightning-in:uye-deniz"] = [Date()]
        try ingest(id: "cool", targets: [me], created: Date().timeIntervalSince1970, signature: nil, lightningSig: nil)
        XCTAssertEqual(model.messages.filter { $0.id == "cool" }.count, 1)
        XCTAssertNil(model.nudgeBurst)

        model.nudgeSentAt["alan-lightning-in:uye-deniz"] = []
        UserDefaults.standard.set([Date().timeIntervalSince1970], forKey: "kode.alan-lightning-in:uye-deniz")
        try ingest(id: "cool-disk", targets: [me], created: Date().timeIntervalSince1970, signature: nil, lightningSig: nil)
        XCTAssertEqual(model.messages.filter { $0.id == "cool-disk" }.count, 1)
        XCTAssertNil(model.nudgeBurst)

        model.demoRoomOccupancy[model.alanRoomKey(alanID: alan.id, roomID: room.id)] = RosterSummary(room: room.id, count: 1, cameras: 0, identities: [me])
        UserDefaults.standard.removeObject(forKey: "kode.alan-lightning-in:uye-deniz")
        try ingest(id: "unseated", targets: [me], created: Date().timeIntervalSince1970, signature: nil, lightningSig: nil)
        XCTAssertEqual(model.messages.filter { $0.id == "unseated" }.count, 1)
        XCTAssertNil(model.nudgeBurst)
    }

    @MainActor
    private func makeInviteAlan(model: AppModel, id: String) -> KodeAlan {
        KodeAlan(
            id: id,
            name: "Kıyı Alanı",
            key: Data(repeating: 6, count: 32),
            inviteCode: "kiyi",
            members: [GroupMember(id: model.kodeID, role: .admin, displayName: "Kaan", signingPub: model.identity.publicIdentity.signing)],
            rooms: [KodeAlanRoom(id: "room-genel", name: "genel", kind: "text")],
            createdAt: Date()
        )
    }

    private func clearAlanKodiInviteDefaults(alanID: String) {
        UserDefaults.standard.removeObject(forKey: "kode.alanKodi.joinSeq.\(alanID)")
        UserDefaults.standard.removeObject(forKey: "kode.alanKodi.introPosted.\(alanID)")
    }

    private func signAlanWire(messageID: String, senderID: String, senderName: String, text: String, kind: String, key: Curve25519.Signing.PrivateKey) throws -> Data {
        let item = SignedHistoryItem(messageID: messageID, senderID: senderID, senderName: senderName, text: text, createdAt: 1_700_000_000, replyTo: nil, kind: kind, signature: Data())
        return try RoomHistoryAuth.sign(RoomHistoryAuth.messageCanonical(item, targetID: nil), privateKey: key)
    }

    private func sealedAlanWire(alan: KodeAlan, room: KodeAlanRoom, messageID: String, senderID: String, senderName: String, kind: String, signature: Data?, key: Curve25519.Signing.PrivateKey, text: String = "sahte") throws -> Data {
        let wire = AlanRoomWireMessage(alanID: alan.id, roomID: room.id, messageID: messageID, text: text, senderName: senderName, senderID: senderID, kind: kind, replyTo: nil, targetID: nil, createdAt: 1_700_000_000, signature: signature, alanKodi: kind == "alanKodi" ? true : nil)
        return try GroupCrypto.seal(try JSONEncoder().encode(wire), groupKey: GroupCrypto.alanRoomKey(alanKey: alan.key, roomID: room.id))
    }
}
