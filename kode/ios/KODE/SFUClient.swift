import Foundation
import KODECore

struct SFUStatus: Equatable {
    var available: Bool
    var e2eeRequired: Bool
}

enum SFUClient {
    static func status() async -> SFUStatus {
        guard let json = await post(path: "/v1/sfu/status", body: [:]) else {
            return SFUStatus(available: false, e2eeRequired: true)
        }
        return SFUStatus(
            available: json["sfu"] as? Bool ?? false,
            e2eeRequired: json["e2eeRequired"] as? Bool ?? true
        )
    }

    static func join(room: String) async -> (sessionId: String, roster: SFURosterSnapshot)? {
        guard let json = await post(path: "/v1/sfu/join", body: ["room": room]),
              json["ok"] as? Bool == true,
              let sessionId = json["sessionId"] as? String
        else { return nil }
        let roster = decodeRoster(json["roster"], room: room)
        if roster == nil {
            CallDiagnosticLog.shared.record("roster-undecodable", detail: "path=join")
        }
        return (sessionId, roster ?? SFURosterSnapshot(room: room, participants: [], cameras: 0, epoch: 1))
    }

    static func push(room: String, sessionId: String, sdp: String, type: String, tracks: [[String: String]]) async -> [String: Any]? {
        await post(path: "/v1/sfu/push", body: [
            "room": room,
            "sessionId": sessionId,
            "sessionDescription": ["sdp": sdp, "type": type],
            "tracks": tracks,
        ])
    }

    static func pull(room: String, sessionId: String, tracks: [[String: String]]) async -> [String: Any]? {
        await post(path: "/v1/sfu/pull", body: [
            "room": room,
            "sessionId": sessionId,
            "tracks": tracks,
        ])
    }

    static func renegotiate(room: String, sessionId: String, sdp: String) async -> [String: Any]? {
        await post(path: "/v1/sfu/renegotiate", body: [
            "room": room,
            "sessionId": sessionId,
            "sessionDescription": ["sdp": sdp, "type": "answer"],
        ])
    }

    static func close(room: String, sessionId: String) async {
        _ = await closeTracks(room: room, sessionId: sessionId, tracks: [], force: true)
    }

    @discardableResult
    static func closeTracks(room: String, sessionId: String, tracks: [[String: String]], force: Bool = false) async -> [String: Any]? {
        await post(path: "/v1/sfu/close", body: [
            "room": room,
            "sessionId": sessionId,
            "force": force,
            "tracks": tracks,
        ])
    }

    static func leave(room: String, sessionId: String) async {
        _ = await post(path: "/v1/sfu/leave", body: ["room": room, "sessionId": sessionId])
    }

    static func summary(room: String) async -> RosterSummary? {
        guard let json = await post(path: "/v1/sfu/summary", body: ["room": room]),
              let raw = json["summary"] as? [String: Any] else { return nil }
        return RosterSummary(
            room: raw["room"] as? String ?? room,
            count: raw["count"] as? Int ?? 0,
            cameras: raw["cameras"] as? Int ?? 0,
            identities: raw["identities"] as? [String] ?? []
        )
    }

    static func roster(room: String) async -> SFURosterSnapshot? {
        guard let json = await post(path: "/v1/sfu/roster", body: ["room": room]) else {
            CallDiagnosticLog.shared.record("roster-failed", detail: "path=roster")
            return nil
        }
        return decodeRosterResponse(json, room: room, path: "roster")
    }

    static func setSelfMuted(room: String, muted: Bool) async -> SFURosterSnapshot? {
        guard let json = await post(path: "/v1/sfu/self-mute", body: ["room": room, "muted": muted]) else {
            CallDiagnosticLog.shared.record("roster-failed", detail: "path=self-mute")
            return nil
        }
        return decodeRosterResponse(json, room: room, path: "self-mute")
    }

    /// A failed, rate-limited, or undecodable roster must not look like an empty room.
    static func decodeRosterResponse(_ json: [String: Any]?, room: String, path: String = "decode") -> SFURosterSnapshot? {
        guard let json else {
            CallDiagnosticLog.shared.record("roster-failed", detail: "path=\(path)")
            return nil
        }
        if json["ok"] as? Bool == false {
            CallDiagnosticLog.shared.record("roster-failed", detail: "path=\(path)")
            return nil
        }
        guard let decoded = decodeRoster(json["roster"], room: room) else {
            CallDiagnosticLog.shared.record("roster-undecodable", detail: "path=\(path)")
            return nil
        }
        return decoded
    }

    static func decodeRoster(_ raw: Any?, room: String) -> SFURosterSnapshot? {
        guard let dict = raw as? [String: Any],
              let data = try? JSONSerialization.data(withJSONObject: dict),
              let decoded = try? JSONDecoder().decode(SFURosterSnapshot.self, from: data)
        else { return nil }
        _ = room
        return decoded
    }

    static func setCamera(room: String, on: Bool, screenShare: Bool) async -> Bool {
        guard let json = await post(path: "/v1/sfu/camera", body: [
            "room": room,
            "on": on,
            "screenShare": screenShare,
        ]) else {
            if screenShare {
                CallDiagnosticLog.shared.record("share-slot-refused", detail: "reason=request-failed")
            }
            return false
        }
        let ok = json["ok"] as? Bool == true
        if screenShare {
            CallDiagnosticLog.shared.record(ok ? "share-slot-claimed" : "share-slot-refused", detail: ok ? "ok" : "reason=server")
        }
        return ok
    }

    private static func post(path: String, body: [String: Any]) async -> [String: Any]? {
        guard let base = URL(string: RelayConfig.baseURL),
              let url = URL(string: path, relativeTo: base)?.absoluteURL
        else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 12
        let payload = (try? JSONSerialization.data(withJSONObject: body)) ?? Data("{}".utf8)
        request.httpBody = payload
        RelayAuth.apply(to: &request, body: payload)
        if RelayRegionGate.blocked { return nil }
        guard let (data, response) = try? await KODEHTTP.session.data(for: request) else { return nil }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if code == 451 {
            RelayRegionGate.blocked = true
            return nil
        }
        if code == 429 { return ["ok": false, "c": "rate_limited"] }
        if code == 503 { return ["ok": false, "c": "sfu_unavailable"] }
        guard code == 200 else { return json }
        return json
    }
}
