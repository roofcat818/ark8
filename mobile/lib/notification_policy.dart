/// Pure notification policy used by the app and unit tests.
class NotifyDecision {
  const NotifyDecision({
    required this.show,
    required this.title,
    required this.body,
    required this.channel,
  });

  final bool show;
  final String title;
  final String body;
  final String channel;
}

const ark8MessagesChannel = 'ark8_messages';
const ark8CallsChannel = 'ark8_calls';
const ark8BackgroundChannel = 'ark8_background_service';

bool shouldNotifyIncoming({
  required bool notificationsEnabled,
  required bool appInForeground,
  required bool locked,
  required String? activeChatPin,
  required String fromPin,
  required String kind,
}) {
  if (!notificationsEnabled) return false;
  if (kind == 'call') return !appInForeground || locked;
  if (!appInForeground || locked) return true;
  return activeChatPin != fromPin;
}

NotifyDecision decideIncomingNotification({
  required bool notificationsEnabled,
  required bool hidePreview,
  required bool locked,
  required bool appInForeground,
  required String? activeChatPin,
  required String fromPin,
  required String senderName,
  required String kind,
  required String preview,
  required String genericMessage,
  required String genericCall,
  required String contactRequest,
}) {
  final show = shouldNotifyIncoming(
    notificationsEnabled: notificationsEnabled,
    appInForeground: appInForeground,
    locked: locked,
    activeChatPin: activeChatPin,
    fromPin: fromPin,
    kind: kind,
  );
  final channel = kind == 'call' ? ark8CallsChannel : ark8MessagesChannel;
  final hide = hidePreview || locked;
  final title = hide ? 'ARK8' : (senderName.trim().isEmpty ? 'ARK8' : senderName.trim());
  final body = kind == 'call'
      ? genericCall
      : kind == 'contact_request'
          ? contactRequest
          : hide
              ? genericMessage
              : (preview.trim().isEmpty ? genericMessage : preview.trim());
  return NotifyDecision(show: show, title: title, body: body, channel: channel);
}

int reconnectDelaySeconds(int attempt) {
  final capped = attempt < 0 ? 0 : (attempt > 4 ? 4 : attempt);
  return 2 * (1 << capped);
}
