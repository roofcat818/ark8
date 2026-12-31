import UserNotifications
import KODECore

/// Rewrites a generic APNs banner with the sender and decrypted preview.
/// If the keyring is missing or the blob does not open, the generic text stays.
final class NotificationService: UNNotificationServiceExtension {
    private var handler: ((UNNotificationContent) -> Void)?
    private var content: UNMutableNotificationContent?

    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        handler = contentHandler
        let mutable = (request.content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
        content = mutable
        applyPreview(to: mutable, userInfo: request.content.userInfo)
        contentHandler(mutable)
        handler = nil
    }

    override func serviceExtensionTimeWillExpire() {
        if let handler, let content {
            handler(content)
        }
    }

    private func applyPreview(to content: UNMutableNotificationContent, userInfo: [AnyHashable: Any]) {
        guard let preview = NotificationKeyring.openPreview(userInfo: userInfo) else {
            content.title = PushPreviewSeal.genericTitle
            if content.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                content.body = PushPreviewSeal.genericBody
            }
            return
        }
        let banner = PushPreviewSeal.banner(preview: preview, hidePreview: NotificationKeyring.hidePreview())
        content.title = banner.title
        content.subtitle = banner.subtitle ?? ""
        content.body = banner.body
        if let target = previewTarget(preview) {
            content.userInfo["kodeTargetType"] = target
        }
    }

    private func previewTarget(_ preview: PushPreviewPlain) -> String? {
        switch preview.target {
        case "dm", "group", "alan":
            return preview.target
        default:
            return nil
        }
    }
}
