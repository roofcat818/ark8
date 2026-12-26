import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'bytes.dart';

Future<Uint8List> _iterateHash(List<int> identityPub, List<int> stableId) async {
  var hash = concatBytes([u32be(1), identityPub, stableId]);
  for (var i = 0; i < 5200; i++) {
    final next = await Sha512().hash(concatBytes([hash, identityPub]));
    hash = Uint8List.fromList(next.bytes);
  }
  return hash;
}

String _digitsFromHash(List<int> hash) {
  final out = StringBuffer();
  for (var i = 0; i < 30; i += 5) {
    var n = BigInt.zero;
    for (final b in hash.sublist(i, i + 5)) {
      n = (n << 8) + BigInt.from(b);
    }
    out.write((n % BigInt.from(100000)).toString().padLeft(5, '0'));
  }
  return out.toString();
}

const sasEmojiAlphabet = [
  '🐶','🐱','🐭','🐹','🐰','🦊','🐻','🐼',
  '🐨','🐯','🦁','🐮','🐷','🐸','🐵','🐔',
  '🐧','🐦','🐤','🦆','🦅','🦉','🦇','🐺',
  '🐗','🐴','🦄','🐝','🪲','🦋','🐌','🐞',
  '🐜','🪰','🪱','🐢','🐍','🦎','🦖','🦕',
  '🐙','🦑','🦐','🦞','🦀','🐡','🐠','🐟',
  '🐬','🐳','🐋','🦈','🐊','🐅','🐆','🦓',
  '🦍','🦧','🦣','🐘','🦛','🦏','🐪','🐫',
];

int _compareKeys(List<int> a, List<int> b) {
  final n = a.length < b.length ? a.length : b.length;
  for (var i = 0; i < n; i++) {
    if (a[i] != b[i]) return a[i] - b[i];
  }
  return a.length - b.length;
}

Future<List<String>> emojiSas(List<int> localSignPub, List<int> remoteSignPub) async {
  final leftFirst = _compareKeys(localSignPub, remoteSignPub) <= 0;
  final first = leftFirst ? localSignPub : remoteSignPub;
  final second = leftFirst ? remoteSignPub : localSignPub;
  final digest = await Sha256().hash(concatBytes([utf8Bytes('ARK8-SAS-v1'), first, second]));
  return [
    for (var i = 0; i < 4; i++) sasEmojiAlphabet[digest.bytes[i] % sasEmojiAlphabet.length],
  ];
}

Future<String> safetyNumber(
  List<int> localSignPub,
  String localPin,
  List<int> remoteSignPub,
  String remotePin,
) async {
  final a = _digitsFromHash(await _iterateHash(localSignPub, utf8Bytes(localPin)));
  final b = _digitsFromHash(await _iterateHash(remoteSignPub, utf8Bytes(remotePin)));
  final combined = a.compareTo(b) < 0 ? '$a$b' : '$b$a';
  return RegExp(r'.{1,5}').allMatches(combined).map((m) => m.group(0)).join(' ');
}
