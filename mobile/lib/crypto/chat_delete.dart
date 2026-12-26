import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'bytes.dart';
import 'pin.dart';

class ChatDeleteState {
  ChatDeleteState({this.localDeleted = false, this.remoteDeleted = false});
  bool localDeleted;
  bool remoteDeleted;

  Map<String, dynamic> toJson() => {
        'localDeleted': localDeleted,
        'remoteDeleted': remoteDeleted,
      };

  factory ChatDeleteState.fromJson(Map<String, dynamic> j) => ChatDeleteState(
        localDeleted: j['localDeleted'] as bool? ?? false,
        remoteDeleted: j['remoteDeleted'] as bool? ?? false,
      );
}

class ChatDeleteOutcome {
  ChatDeleteOutcome({
    required this.state,
    required this.wipeLocalMessages,
    required this.sendDeleteRequest,
    required this.fullWipe,
  });
  final ChatDeleteState state;
  final bool wipeLocalMessages;
  final bool sendDeleteRequest;
  final bool fullWipe;
}

String pairId(String pinA, String pinB) {
  final pins = [normalizePin(pinA), normalizePin(pinB)]..sort();
  return '${pins[0]}:${pins[1]}';
}

Future<String> pairHash(String pinA, String pinB) async {
  final digest = await Sha256().hash(utf8Bytes('ARK8-Pair-v1|${pairId(pinA, pinB)}'));
  return bytesToHex(digest.bytes);
}

ChatDeleteOutcome applyLocalDelete(ChatDeleteState state) {
  final next = ChatDeleteState(localDeleted: true, remoteDeleted: state.remoteDeleted);
  return ChatDeleteOutcome(
    state: next,
    wipeLocalMessages: true,
    sendDeleteRequest: true,
    fullWipe: next.localDeleted && next.remoteDeleted,
  );
}

ChatDeleteOutcome applyRemoteDelete(ChatDeleteState state) {
  final next = ChatDeleteState(localDeleted: state.localDeleted, remoteDeleted: true);
  return ChatDeleteOutcome(
    state: next,
    wipeLocalMessages: next.localDeleted,
    sendDeleteRequest: false,
    fullWipe: next.localDeleted && next.remoteDeleted,
  );
}

// keep dart:convert available for callers that persist state
String encodeDeleteState(ChatDeleteState s) => jsonEncode(s.toJson());
