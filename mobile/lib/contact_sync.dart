import 'models.dart';

/// Idempotent contact merge keyed by permanent PIN.
Contact mergeContact({
  required Contact? existing,
  required String pin,
  String? signPub,
  String? dhPub,
  String? displayName,
  String? characterId,
  String? photoB64,
  String? status,
  String? statusText,
  String? linkStatus,
  bool allowRename = true,
}) {
  final nextStatus = _nextLinkStatus(existing?.linkStatus, linkStatus);
  final incomingName = displayName?.trim();
  final keepCustomName = existing?.nameCustomized == true;
  final renamed = allowRename && !keepCustomName && incomingName != null && incomingName.isNotEmpty;
  return Contact(
    pin: pin,
    signPub: (signPub != null && signPub.isNotEmpty) ? signPub : (existing?.signPub ?? ''),
    dhPub: (dhPub != null && dhPub.isNotEmpty) ? dhPub : (existing?.dhPub ?? ''),
    displayName: renamed ? incomingName : (existing?.displayName ?? incomingName),
    verified: existing?.verified ?? false,
    characterId: characterId ?? existing?.characterId,
    photoB64: photoB64 ?? existing?.photoB64,
    status: status ?? existing?.status,
    statusText: statusText ?? existing?.statusText,
    linkStatus: nextStatus,
    nameCustomized: existing?.nameCustomized ?? false,
    chatTheme: existing?.chatTheme,
  );
}

String _nextLinkStatus(String? current, String? incoming) {
  if (current == 'accepted' || incoming == 'accepted') return 'accepted';
  if (incoming == 'pending_outgoing' && current == 'pending_incoming') return 'pending_incoming';
  return incoming ?? current ?? 'pending_incoming';
}

bool contactKeysChanged(Contact contact, {String? signPub, String? dhPub}) {
  if (signPub != null && signPub.isNotEmpty && contact.signPub.isNotEmpty && contact.signPub != signPub) {
    return true;
  }
  if (dhPub != null && dhPub.isNotEmpty && contact.dhPub.isNotEmpty && contact.dhPub != dhPub) {
    return true;
  }
  return false;
}

enum ContactHandshake { keep, pendingIncoming, pendingOutgoing, accept }

ContactHandshake onOutgoingContactRequest(String? current) {
  if (current == 'accepted') return ContactHandshake.keep;
  if (current == 'pending_incoming') return ContactHandshake.accept;
  return ContactHandshake.pendingOutgoing;
}

ContactHandshake onIncomingContactRequest(String? current) {
  if (current == 'accepted') return ContactHandshake.keep;
  if (current == 'pending_outgoing') return ContactHandshake.accept;
  return ContactHandshake.pendingIncoming;
}

bool shouldQueueUntilPeerReturns(Object error) {
  final text = error.toString().toLowerCase();
  return text.contains('contact_not_found') ||
      text.contains('not_found') ||
      text.contains('unknown_recipient') ||
      text.contains('session') ||
      text.contains('bundle');
}
