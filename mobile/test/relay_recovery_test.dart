import 'package:ark8/contact_sync.dart';
import 'package:ark8/crypto/pin.dart';
import 'package:ark8/models.dart';
import 'package:ark8/relay_recovery.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('auth_failed and unknown account always trigger re-registration even without prekeys', () {
    expect(needsRelayReregister(StateError('auth_failed')), true);
    expect(needsRelayReregister(StateError('unknown_account')), true);
    expect(needsRelayReregister(StateError('401:auth_failed')), true);
    expect(needsRelayReregister(StateError('404:not_found')), true);
    expect(needsRelayReregister(StateError('relay_timeout')), false);
    const preKeysMissing = true;
    expect(preKeysMissing && needsRelayReregister(StateError('unknown_account')), true);
  });

  test('successful auth clears the connecting banner', () {
    expect(relayAuthSucceeded(connected: true, connecting: false), true);
    expect(relayAuthSucceeded(connected: false, connecting: true), false);
    expect(relayAuthSucceeded(connected: true, connecting: true), false);
  });

  test('reconnect backoff is capped and never stops', () {
    expect(reconnectDelaySeconds(0), 1);
    expect(reconnectDelaySeconds(1), 2);
    expect(reconnectDelaySeconds(2), 4);
    expect(reconnectDelaySeconds(3), 8);
    expect(reconnectDelaySeconds(4), 15);
    expect(reconnectDelaySeconds(20), 15);
  });

  test('contact_request and contact_accept stay idempotent across reconnects', () {
    final accepted = Contact(
      pin: 'PEERPIN1',
      signPub: 'sign-a',
      dhPub: 'dh-a',
      displayName: 'NOVA',
      linkStatus: 'accepted',
      nameCustomized: true,
    );
    final afterRequest = mergeContact(
      existing: accepted,
      pin: 'PEERPIN1',
      displayName: 'Other',
      linkStatus: 'pending_incoming',
    );
    expect(afterRequest.linkStatus, 'accepted');
    expect(afterRequest.displayName, 'NOVA');
    expect(afterRequest.signPub, 'sign-a');

    final afterAccept = mergeContact(
      existing: afterRequest,
      pin: 'PEERPIN1',
      signPub: 'sign-a',
      dhPub: 'dh-a',
      linkStatus: 'accepted',
    );
    expect(afterAccept.linkStatus, 'accepted');
    expect(afterAccept.pin, 'PEERPIN1');

    final restored = Contact.fromJson(afterAccept.toJson());
    expect(restored.linkStatus, 'accepted');
    expect(restored.displayName, 'NOVA');
  });

  test('peer re-registration refreshes keys without dropping the contact', () {
    final contact = Contact(pin: 'PEERPIN1', signPub: 'old-sign', dhPub: 'old-dh', linkStatus: 'accepted');
    expect(contactKeysChanged(contact, signPub: 'new-sign', dhPub: 'old-dh'), true);
    final refreshed = mergeContact(
      existing: contact,
      pin: contact.pin,
      signPub: 'new-sign',
      dhPub: 'new-dh',
    );
    expect(refreshed.pin, 'PEERPIN1');
    expect(refreshed.linkStatus, 'accepted');
    expect(refreshed.signPub, 'new-sign');
    expect(shouldQueueUntilPeerReturns(StateError('contact_not_found')), true);
  });

  test('PIN input accepts compact, dashed, lowercase, and spaced forms', () {
    expect(formatPin('abcd1234'), 'ABCD-1234');
    expect(formatPin('abcd-1234'), 'ABCD-1234');
    expect(formatPin(' abcd 1234 '), 'ABCD-1234');
    expect(normalizePin('ABCD1234'), 'ABCD1234');
  });

  test('mutual friend requests auto-accept on both sides', () {
    expect(onOutgoingContactRequest(null), ContactHandshake.pendingOutgoing);
    expect(onIncomingContactRequest(null), ContactHandshake.pendingIncoming);
    expect(onOutgoingContactRequest('pending_incoming'), ContactHandshake.accept);
    expect(onIncomingContactRequest('pending_outgoing'), ContactHandshake.accept);
    expect(onIncomingContactRequest('accepted'), ContactHandshake.keep);
    expect(onOutgoingContactRequest('accepted'), ContactHandshake.keep);
  });
}
