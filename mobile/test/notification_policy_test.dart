import 'package:ark8/notification_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('background and other-chat arrivals notify, open chat does not', () {
    expect(
      shouldNotifyIncoming(
        notificationsEnabled: true,
        appInForeground: false,
        locked: false,
        activeChatPin: 'PEER',
        fromPin: 'PEER',
        kind: 'message',
      ),
      true,
    );
    expect(
      shouldNotifyIncoming(
        notificationsEnabled: true,
        appInForeground: true,
        locked: false,
        activeChatPin: 'PEER',
        fromPin: 'PEER',
        kind: 'message',
      ),
      false,
    );
    expect(
      shouldNotifyIncoming(
        notificationsEnabled: true,
        appInForeground: true,
        locked: false,
        activeChatPin: 'OTHER',
        fromPin: 'PEER',
        kind: 'message',
      ),
      true,
    );
    expect(
      shouldNotifyIncoming(
        notificationsEnabled: false,
        appInForeground: false,
        locked: false,
        activeChatPin: null,
        fromPin: 'PEER',
        kind: 'message',
      ),
      false,
    );
  });

  test('locked or private preview never leaks plaintext', () {
    final hidden = decideIncomingNotification(
      notificationsEnabled: true,
      hidePreview: true,
      locked: false,
      appInForeground: false,
      activeChatPin: null,
      fromPin: 'PEER',
      senderName: 'NOVA',
      kind: 'message',
      preview: 'secret dinner plan',
      genericMessage: 'Yeni şifreli mesaj',
      genericCall: 'Gelen şifreli arama',
      contactRequest: 'Yeni kişi isteği',
    );
    expect(hidden.show, true);
    expect(hidden.title, 'ARK8');
    expect(hidden.body, 'Yeni şifreli mesaj');
    expect(hidden.body.contains('secret'), false);

    final locked = decideIncomingNotification(
      notificationsEnabled: true,
      hidePreview: false,
      locked: true,
      appInForeground: true,
      activeChatPin: 'PEER',
      fromPin: 'PEER',
      senderName: 'NOVA',
      kind: 'message',
      preview: 'secret dinner plan',
      genericMessage: 'New encrypted message',
      genericCall: 'Incoming encrypted call',
      contactRequest: 'New contact request',
    );
    expect(locked.show, true);
    expect(locked.body, 'New encrypted message');
  });

  test('reconnect backoff grows and caps for background sync', () {
    expect(reconnectDelaySeconds(0), 2);
    expect(reconnectDelaySeconds(1), 4);
    expect(reconnectDelaySeconds(2), 8);
    expect(reconnectDelaySeconds(9), 32);
  });
}
