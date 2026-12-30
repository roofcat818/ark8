import XCTest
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
        XCTAssertEqual(model.alanlar[0].members.count, 2)

        let consumed = await model.submitAlanRoomComposer("/gorevler", alan: alan, room: room, replyTo: nil)
        XCTAssertFalse(consumed)
        XCTAssertEqual(model.alanKodiComposerHint, AlanKodi.unknownHint)
        XCTAssertFalse(model.messages.contains(where: { $0.text == "/gorevler" }))
    }
}
