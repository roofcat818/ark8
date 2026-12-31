import Foundation
import KODECore

struct ChatHistoryRemoteMessage {
    var id: String
    var clientId: String
    var seq: Int
    var senderIdentity: String
    var kind: String
    var cipher: Data
    var replyTo: String?
    var targetId: String?
    var createdAt: Date
    var editedAt: Date?
    var deleted: Bool
}

struct ChatHistoryPage {
    var messages: [ChatHistoryRemoteMessage]
    var hasMore: Bool
    var pins: [String]
}

enum ChatHistoryClient {
    static func send(
        conversation: String,
        clientId: String,
        kind: String,
        cipher: Data,
        replyTo: String? = nil,
        targetId: String? = nil
    ) async -> ChatHistoryRemoteMessage? {
        var body: [String: Any] = [
            "conversation": conversation,
            "clientId": clientId,
            "kind": kind,
            "cipher": cipher.base64EncodedString(),
        ]
        if let replyTo { body["replyTo"] = replyTo }
        if let targetId { body["targetId"] = targetId }
        guard let json = await post("/v1/chat/send", body) else { return nil }
        return parseMessage(json["message"] as? [String: Any])
    }

    static func edit(conversation: String, id: String, cipher: Data) async -> Bool {
        await post("/v1/chat/edit", [
            "conversation": conversation,
            "id": id,
            "cipher": cipher.base64EncodedString(),
        ]) != nil
    }

    static func delete(conversation: String, id: String) async -> Bool {
        await post("/v1/chat/delete", ["conversation": conversation, "id": id]) != nil
    }

    static func history(conversation: String, beforeSeq: Int?) async -> ChatHistoryPage? {
        var body: [String: Any] = ["conversation": conversation, "limit": ChatHistorySyncPlan.pageSize]
        if let beforeSeq, beforeSeq > 0 { body["beforeSeq"] = beforeSeq }
        return await page("/v1/chat/history", body)
    }

    static func catchup(conversation: String, afterSeq: Int) async -> ChatHistoryPage? {
        await page("/v1/chat/catchup", [
            "conversation": conversation,
            "afterSeq": afterSeq,
            "limit": ChatHistorySyncPlan.pageSize,
        ])
    }

    static func conversations() async -> [String] {
        guard let json = await post("/v1/chat/conversations", [:]) else { return [] }
        return json["conversations"] as? [String] ?? []
    }

    private static func page(_ path: String, _ body: [String: Any]) async -> ChatHistoryPage? {
        guard let json = await post(path, body) else { return nil }
        let rows = (json["messages"] as? [[String: Any]] ?? []).compactMap(parseMessage)
        return ChatHistoryPage(
            messages: rows,
            hasMore: json["hasMore"] as? Bool ?? false,
            pins: json["pins"] as? [String] ?? []
        )
    }

    private static func parseMessage(_ raw: [String: Any]?) -> ChatHistoryRemoteMessage? {
        guard let raw,
              let id = raw["id"] as? String,
              let clientId = raw["clientId"] as? String,
              let seq = raw["seq"] as? Int,
              let sender = raw["senderIdentity"] as? String,
              let kind = raw["kind"] as? String
        else { return nil }
        let cipherText = raw["cipher"] as? String ?? ""
        let created = (raw["createdAt"] as? Double) ?? Double(raw["createdAt"] as? Int ?? 0)
        let edited = raw["editedAt"] as? Double
        return ChatHistoryRemoteMessage(
            id: id,
            clientId: clientId,
            seq: seq,
            senderIdentity: sender,
            kind: kind,
            cipher: Data(base64Encoded: cipherText) ?? Data(),
            replyTo: raw["replyTo"] as? String,
            targetId: raw["targetId"] as? String,
            createdAt: Date(timeIntervalSince1970: created / 1000),
            editedAt: edited.map { Date(timeIntervalSince1970: $0 / 1000) },
            deleted: raw["deleted"] as? Bool ?? false
        )
    }

    private static func post(_ path: String, _ body: [String: Any]) async -> [String: Any]? {
        guard let base = URL(string: RelayConfig.baseURL),
              let url = URL(string: path, relativeTo: base)?.absoluteURL
        else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30
        let payload = (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
        request.httpBody = payload
        RelayAuth.apply(to: &request, body: payload)
        guard let (data, response) = try? await KODEHTTP.session.data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["ok"] as? Bool == true
        else { return nil }
        return json
    }
}
