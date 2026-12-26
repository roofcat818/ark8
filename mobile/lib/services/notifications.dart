import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';

import '../l10n/ark8_l10n.dart';
import '../notification_policy.dart';

class NotificationService {
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;
  int _nextId = 100;

  Future<void> init() async {
    if (_ready) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(android: android, iOS: darwin),
      );
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(const AndroidNotificationChannel(
        ark8MessagesChannel,
        'ARK8 messages',
        description: 'Encrypted message alerts',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      ));
      await androidPlugin?.createNotificationChannel(const AndroidNotificationChannel(
        ark8CallsChannel,
        'ARK8 calls',
        description: 'Incoming encrypted calls',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      ));
      await androidPlugin?.createNotificationChannel(const AndroidNotificationChannel(
        ark8BackgroundChannel,
        'ARK8 background sync',
        description: 'Keeps encrypted delivery alive',
        importance: Importance.low,
        playSound: false,
        enableVibration: false,
        showBadge: false,
      ));
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<bool> requestPermission() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final status = await Permission.notification.request();
        return status.isGranted || status.isLimited;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
        return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
      }
    } catch (_) {}
    return true;
  }

  Future<void> showIncoming({
    required NotifyDecision decision,
    String? payload,
  }) async {
    if (!decision.show) return;
    await init();
    if (!_ready) return;
    final id = _nextId++;
    final android = AndroidNotificationDetails(
      decision.channel,
      decision.channel == ark8CallsChannel ? 'ARK8 calls' : 'ARK8 messages',
      channelDescription: decision.channel == ark8CallsChannel ? 'Incoming encrypted calls' : 'Encrypted message alerts',
      importance: decision.channel == ark8CallsChannel ? Importance.max : Importance.high,
      priority: decision.channel == ark8CallsChannel ? Priority.max : Priority.high,
      category: decision.channel == ark8CallsChannel ? AndroidNotificationCategory.call : AndroidNotificationCategory.message,
      fullScreenIntent: decision.channel == ark8CallsChannel,
      playSound: true,
      enableVibration: true,
    );
    const darwin = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    try {
      await _plugin.show(
        id: id,
        title: decision.title,
        body: decision.body,
        notificationDetails: NotificationDetails(android: android, iOS: darwin),
        payload: payload,
      );
    } catch (_) {}
  }

  Future<void> cancelAll() async {
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }
}

NotifyDecision notificationForIncoming({
  required Ark8L10n l10n,
  required bool notificationsEnabled,
  required bool hidePreview,
  required bool locked,
  required bool appInForeground,
  required String? activeChatPin,
  required String fromPin,
  required String senderName,
  required String kind,
  required String preview,
}) {
  return decideIncomingNotification(
    notificationsEnabled: notificationsEnabled,
    hidePreview: hidePreview,
    locked: locked,
    appInForeground: appInForeground,
    activeChatPin: activeChatPin,
    fromPin: fromPin,
    senderName: senderName,
    kind: kind,
    preview: preview,
    genericMessage: l10n.t('newEncryptedMessage'),
    genericCall: l10n.t('incomingEncryptedCall'),
    contactRequest: l10n.t('newContactRequestNotice'),
  );
}
