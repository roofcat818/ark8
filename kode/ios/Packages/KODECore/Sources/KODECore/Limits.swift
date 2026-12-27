import Foundation

/// Shared KODE limits. Keep in sync with `kode/relay-worker/src/constants.ts`.
public enum KodeLimits {
    public static let groupMembersMax = 8
    public static let voiceParticipantsMax = 8
    public static let simultaneousCamerasMax = 4
    public static let roomsPerAlanMax = 8
    public static let alanMembersMax = 50
    public static let cameraWidthPx = 320
    public static let cameraFps = 9
}
