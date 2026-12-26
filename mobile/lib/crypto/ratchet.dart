import 'dart:convert';
import 'dart:typed_data';
import 'aead.dart';
import 'bytes.dart';
import 'identity.dart';
import 'kdf.dart';

const _maxSkip = 1000;
const _maxSkippedKeys = 2000;

void _wipe(Uint8List? bytes) {
  if (bytes == null) return;
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = 0;
  }
}

class RatchetHeader {
  RatchetHeader({required this.dh, required this.pn, required this.n});
  final String dh;
  final int pn;
  final int n;

  Map<String, dynamic> toJson() => {'dh': dh, 'pn': pn, 'n': n};

  factory RatchetHeader.fromJson(Map<String, dynamic> j) => RatchetHeader(
        dh: j['dh'] as String,
        pn: j['pn'] as int,
        n: j['n'] as int,
      );
}

class EncryptedRatchetMessage {
  EncryptedRatchetMessage({required this.header, required this.ciphertext});
  final RatchetHeader header;
  final String ciphertext;

  Map<String, dynamic> toJson() => {
        'header': header.toJson(),
        'ciphertext': ciphertext,
      };

  factory EncryptedRatchetMessage.fromJson(Map<String, dynamic> j) =>
      EncryptedRatchetMessage(
        header: RatchetHeader.fromJson(j['header'] as Map<String, dynamic>),
        ciphertext: j['ciphertext'] as String,
      );
}

class RatchetState {
  RatchetState({
    required this.dhsSk,
    required this.dhsPk,
    required this.dhrPk,
    required this.rk,
    required this.cks,
    required this.ckr,
    required this.ns,
    required this.nr,
    required this.pn,
    required this.skipped,
  });

  Uint8List dhsSk;
  Uint8List dhsPk;
  Uint8List? dhrPk;
  Uint8List rk;
  Uint8List? cks;
  Uint8List? ckr;
  int ns;
  int nr;
  int pn;
  Map<String, String> skipped;

  Map<String, dynamic> toJson() => {
        'dhsSk': bytesToB64(dhsSk),
        'dhsPk': bytesToB64(dhsPk),
        'dhrPk': dhrPk == null ? null : bytesToB64(dhrPk!),
        'rk': bytesToB64(rk),
        'cks': cks == null ? null : bytesToB64(cks!),
        'ckr': ckr == null ? null : bytesToB64(ckr!),
        'ns': ns,
        'nr': nr,
        'pn': pn,
        'skipped': skipped,
      };

  factory RatchetState.fromJson(Map<String, dynamic> j) => RatchetState(
        dhsSk: b64ToBytes(j['dhsSk'] as String),
        dhsPk: b64ToBytes(j['dhsPk'] as String),
        dhrPk: j['dhrPk'] == null ? null : b64ToBytes(j['dhrPk'] as String),
        rk: b64ToBytes(j['rk'] as String),
        cks: j['cks'] == null ? null : b64ToBytes(j['cks'] as String),
        ckr: j['ckr'] == null ? null : b64ToBytes(j['ckr'] as String),
        ns: j['ns'] as int,
        nr: j['nr'] as int,
        pn: j['pn'] as int,
        skipped: Map<String, String>.from(j['skipped'] as Map? ?? {}),
      );
}

String _skipKey(List<int> dhPub, int n) => '${bytesToHex(dhPub)}:$n';

Uint8List _headerAad(RatchetHeader header, List<int> associatedData) {
  return concatBytes([
    associatedData,
    utf8Bytes(jsonEncode({'dh': header.dh, 'pn': header.pn, 'n': header.n})),
  ]);
}

Future<RatchetState> initAlice(List<int> sharedSecret, List<int> bobRatchetPub) async {
  final dhs = await x25519Keygen();
  final dhOut = await x25519Shared(dhs.secretKey, bobRatchetPub);
  final rooted = await kdfRoot(sharedSecret, dhOut);
  return RatchetState(
    dhsSk: dhs.secretKey,
    dhsPk: dhs.publicKey,
    dhrPk: Uint8List.fromList(bobRatchetPub),
    rk: rooted.rootKey,
    cks: rooted.chainKey,
    ckr: null,
    ns: 0,
    nr: 0,
    pn: 0,
    skipped: {},
  );
}

RatchetState initBob(List<int> sharedSecret, List<int> bobSignedSecret, List<int> bobSignedPub) {
  return RatchetState(
    dhsSk: Uint8List.fromList(bobSignedSecret),
    dhsPk: Uint8List.fromList(bobSignedPub),
    dhrPk: null,
    rk: Uint8List.fromList(sharedSecret),
    cks: null,
    ckr: null,
    ns: 0,
    nr: 0,
    pn: 0,
    skipped: {},
  );
}

Future<void> _skipMessageKeys(RatchetState state, int until) async {
  if (state.ckr == null || state.dhrPk == null) return;
  if (until - state.nr > _maxSkip) throw StateError('too many skipped messages');
  if (state.skipped.length + (until - state.nr) > _maxSkippedKeys) {
    throw StateError('skipped message key map is full');
  }
  while (state.nr < until) {
    final prev = state.ckr;
    final stepped = await kdfChain(state.ckr!);
    state.skipped[_skipKey(state.dhrPk!, state.nr)] = bytesToB64(stepped.messageKey);
    _wipe(stepped.messageKey);
    _wipe(prev);
    state.ckr = stepped.nextChainKey;
    state.nr += 1;
  }
}

Future<void> _dhRatchet(RatchetState state, RatchetHeader header) async {
  state.pn = state.ns;
  state.ns = 0;
  state.nr = 0;
  state.dhrPk = b64ToBytes(header.dh);
  final oldDhs = state.dhsSk;
  final oldRk = state.rk;
  final dhRecv = await x25519Shared(state.dhsSk, state.dhrPk!);
  final recv = await kdfRoot(state.rk, dhRecv);
  _wipe(dhRecv);
  state.rk = recv.rootKey;
  state.ckr = recv.chainKey;
  final newDhs = await x25519Keygen();
  state.dhsSk = newDhs.secretKey;
  state.dhsPk = newDhs.publicKey;
  _wipe(oldDhs);
  final dhSend = await x25519Shared(state.dhsSk, state.dhrPk!);
  final send = await kdfRoot(state.rk, dhSend);
  _wipe(dhSend);
  _wipe(oldRk);
  state.rk = send.rootKey;
  state.cks = send.chainKey;
}

Future<EncryptedRatchetMessage> ratchetEncrypt(
  RatchetState state,
  List<int> plaintext,
  List<int> associatedData,
) async {
  if (state.cks == null) throw StateError('sending chain is not initialized');
  final prev = state.cks;
  final stepped = await kdfChain(state.cks!);
  _wipe(prev);
  state.cks = stepped.nextChainKey;
  final header = RatchetHeader(dh: bytesToB64(state.dhsPk), pn: state.pn, n: state.ns);
  state.ns += 1;
  final aeadKey = await deriveAeadKey(stepped.messageKey);
  final packed = await aeadEncrypt(aeadKey, plaintext, _headerAad(header, associatedData));
  _wipe(stepped.messageKey);
  _wipe(aeadKey);
  return EncryptedRatchetMessage(header: header, ciphertext: bytesToB64(packed));
}

Future<Uint8List> ratchetDecrypt(
  RatchetState state,
  EncryptedRatchetMessage message,
  List<int> associatedData,
) async {
  final headerDh = b64ToBytes(message.header.dh);
  final skippedId = _skipKey(headerDh, message.header.n);
  final skipped = state.skipped[skippedId];
  if (skipped != null) {
    final mk = b64ToBytes(skipped);
    state.skipped.remove(skippedId);
    return aeadDecrypt(
      await deriveAeadKey(mk),
      b64ToBytes(message.ciphertext),
      _headerAad(message.header, associatedData),
    );
  }

  if (state.dhrPk == null || !equalBytes(state.dhrPk!, headerDh)) {
    if (state.ckr != null && state.dhrPk != null) {
      await _skipMessageKeys(state, message.header.pn);
    }
    await _dhRatchet(state, message.header);
  }

  await _skipMessageKeys(state, message.header.n);
  if (state.ckr == null) throw StateError('receiving chain is not initialized');
  final stepped = await kdfChain(state.ckr!);
  state.ckr = stepped.nextChainKey;
  state.nr += 1;
  return aeadDecrypt(
    await deriveAeadKey(stepped.messageKey),
    b64ToBytes(message.ciphertext),
    _headerAad(message.header, associatedData),
  );
}
