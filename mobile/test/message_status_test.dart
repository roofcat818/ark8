import 'dart:typed_data';

import 'package:ark8/app_state.dart';
import 'package:ark8/crypto/crypto.dart';
import 'package:ark8/l10n/ark8_l10n.dart';
import 'package:ark8/message_status.dart';
import 'package:ark8/models.dart';
import 'package:ark8/screens.dart';
import 'package:ark8/services/secure_store.dart';
import 'package:ark8/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class MemorySecureStore extends SecureStore {
  Map<String, dynamic> vault = {};

  @override
  Future<void> writeIdentity(Identity identity) async {}

  @override
  Future<Identity?> readIdentity() async => null;

  @override
  Future<void> writePreKeys(LocalPreKeys keys) async {}

  @override
  Future<LocalPreKeys?> readPreKeys() async => null;

  @override
  Future<Uint8List> dbKey() async => Uint8List(32);

  @override
  Future<void> writeLockPin(String pin) async {}

  @override
  Future<String?> readLockPin() async => null;

  @override
  Future<void> writeSettings(Map<String, dynamic> settings) async {}

  @override
  Future<Map<String, dynamic>> readSettings() async => {};

  @override
  Future<void> writeVault(Map<String, dynamic> vault) async {
    this.vault = Map<String, dynamic>.from(vault);
  }

  @override
  Future<Map<String, dynamic>> readVault() async => vault;

  @override
  Future<void> panicWipe() async {
    vault = {};
  }
}

Widget _wrap(Ark8L10n l10n, Widget child) {
  return MaterialApp(
    theme: Ark8Theme.dark(),
    home: Directionality(
      textDirection: l10n.isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Ark8L10nScope(
        l10n: l10n,
        child: child,
      ),
    ),
  );
}

void main() {
  test('outgoing status never rewinds and maps read to delivered when receipts are off', () {
    var status = 'sending';
    advanceOutgoingStatus(status, 'sent', (next) => status = next);
    advanceOutgoingStatus(status, 'delivered', (next) => status = next);
    advanceOutgoingStatus(status, 'sent', (next) => status = next);
    expect(status, 'delivered');
    advanceOutgoingStatus(status, 'read', (next) => status = next);
    advanceOutgoingStatus(status, 'delivered', (next) => status = next);
    expect(status, 'read');

    expect(outgoingStatusKey('sending', readReceipts: true), 'statusSending');
    expect(outgoingStatusKey('sent', readReceipts: true), 'statusSending');
    expect(outgoingStatusKey('failed', readReceipts: false), 'statusNotDelivered');
    expect(outgoingStatusKey('delivered', readReceipts: false), 'statusDelivered');
    expect(outgoingStatusKey('read', readReceipts: true), 'statusRead');
    expect(outgoingStatusKey('read', readReceipts: false), 'statusDelivered');
    expect(outgoingStatusColor('read', readReceipts: true), Ark8Theme.amber);
    expect(outgoingStatusColor('delivered', readReceipts: true), Ark8Theme.delivered);
    expect(outgoingStatusColor('failed', readReceipts: true), Ark8Theme.notDelivered);
  });

  testWidgets('consecutive outgoing messages keep İletildi/Okundu/İletilmedi labels', (tester) async {
    final state = AppState(store: MemorySecureStore());
    final identity = await generateIdentity();
    final peer = await generateIdentity();
    state.identity = identity;
    state.ready = true;
    state.locked = false;
    state.languageOverride = 'tr';
    state.resolvedLanguage = 'tr';
    state.vault.contacts[peer.pin] = Contact(
      pin: peer.pin,
      signPub: bytesToB64(peer.sign.publicKey),
      dhPub: bytesToB64(peer.dh.publicKey),
      displayName: 'NOVA',
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    state.vault.chats[peer.pin] = ChatThread(
      pin: peer.pin,
      messages: [
        ChatMessage(id: 'out-1', chatPin: peer.pin, outgoing: true, body: 'bir', sentAt: now - 3000, status: 'sent'),
        ChatMessage(id: 'out-2', chatPin: peer.pin, outgoing: true, body: 'iki', sentAt: now - 2000, status: 'sent'),
        ChatMessage(id: 'out-3', chatPin: peer.pin, outgoing: true, body: 'üç', sentAt: now - 1000, status: 'sent'),
        ChatMessage(id: 'out-4', chatPin: peer.pin, outgoing: true, body: 'dört', sentAt: now, status: 'failed'),
      ],
    );

    await tester.pumpWidget(_wrap(const Ark8L10n('tr'), ChatScreen(state: state, pin: peer.pin)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('bir'), findsOneWidget);
    expect(find.text('iki'), findsOneWidget);
    expect(find.text('üç'), findsOneWidget);
    expect(find.text('Gönderiliyor'), findsNWidgets(3));
    expect(find.text('İletilmedi'), findsOneWidget);
    expect(find.text('D'), findsNothing);
    expect(find.text('R'), findsNothing);

    state.applyOutgoingStatus('out-1', 'delivered');
    state.applyOutgoingStatus('out-2', 'delivered');
    state.applyOutgoingStatus('out-3', 'delivered');
    await tester.pump();
    expect(find.text('İletildi'), findsNWidgets(3));
    expect(find.text('Gönderiliyor'), findsNothing);
    expect(find.text('İletilmedi'), findsOneWidget);

    state.applyOutgoingStatus('out-1', 'read');
    state.applyOutgoingStatus('out-2', 'read');
    state.applyOutgoingStatus('out-3', 'read');
    await tester.pump();
    expect(find.text('Okundu'), findsNWidgets(3));
    expect(find.text('İletildi'), findsNothing);
    expect(find.text('İletilmedi'), findsOneWidget);

    await state.setPrivacy(readReceipts: false);
    await tester.pump();
    expect(find.text('Okundu'), findsNothing);
    expect(find.text('İletildi'), findsNWidgets(3));
    expect(find.text('İletilmedi'), findsOneWidget);

    final delivered = tester.widget<Text>(find.byKey(const ValueKey('msg-status-out-1')));
    final failed = tester.widget<Text>(find.byKey(const ValueKey('msg-status-out-4')));
    expect(delivered.data, 'İletildi');
    expect(delivered.style?.color, Ark8Theme.delivered);
    expect(failed.data, 'İletilmedi');
    expect(failed.style?.color, Ark8Theme.notDelivered);
  });
}
