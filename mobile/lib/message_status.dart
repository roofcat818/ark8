import 'package:material_ui/material_ui.dart';

import 'l10n/ark8_l10n.dart';
import 'theme.dart';

/// Rank used so a late ACK cannot overwrite a newer receipt.
int outgoingStatusRank(String status) {
  switch (status) {
    case 'failed':
      return 0;
    case 'sending':
      return 1;
    case 'sent':
      return 2;
    case 'delivered':
      return 3;
    case 'read':
      return 4;
    default:
      return 1;
  }
}

/// Advances an outgoing message without letting a slower event rewind it.
void advanceOutgoingStatus(String current, String next, void Function(String status) apply) {
  if (next == 'failed') {
    if (current != 'delivered' && current != 'read') apply('failed');
    return;
  }
  if (outgoingStatusRank(next) > outgoingStatusRank(current)) apply(next);
}

/// Visible label key for an outgoing bubble.
///
/// When read receipts are off, a `read` message still shows Delivered.
/// Failed / Not delivered stays visible either way.
String outgoingStatusKey(String status, {required bool readReceipts}) {
  if (status == 'failed') return 'statusNotDelivered';
  if (status == 'read' && readReceipts) return 'statusRead';
  if (status == 'delivered' || status == 'read') return 'statusDelivered';
  return 'statusSending';
}

Color outgoingStatusColor(String status, {required bool readReceipts}) {
  if (status == 'failed') return Ark8Theme.notDelivered;
  if (status == 'read' && readReceipts) return Ark8Theme.amber;
  if (status == 'delivered' || status == 'read') return Ark8Theme.delivered;
  return Ark8Theme.muted;
}

class MessageStatusLabel extends StatelessWidget {
  const MessageStatusLabel({
    super.key,
    required this.status,
    required this.readReceipts,
    this.messageId,
  });

  final String status;
  final bool readReceipts;
  final String? messageId;

  @override
  Widget build(BuildContext context) {
    final l10n = Ark8L10n.of(context);
    final keyName = outgoingStatusKey(status, readReceipts: readReceipts);
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Text(
        l10n.t(keyName),
        key: messageId == null ? null : ValueKey('msg-status-$messageId'),
        style: TextStyle(
          color: outgoingStatusColor(status, readReceipts: readReceipts),
          fontWeight: FontWeight.w600,
          fontSize: 11,
          letterSpacing: 0.1,
        ),
      ),
    );
  }
}
