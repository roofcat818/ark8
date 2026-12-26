import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../crypto/crypto.dart';

class RelayClient {
  RelayClient({required this.baseUrl});

  final String baseUrl;
  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get messages => _messages.stream;
  bool connected = false;
  Map<String, dynamic>? turn;
  String iceTransportPolicy = 'relay';

  Uri get _http => Uri.parse(baseUrl);
  Uri get _ws {
    final u = Uri.parse(baseUrl);
    final scheme = u.scheme == 'https' ? 'wss' : 'ws';
    return u.replace(scheme: scheme, path: '/v1/ws');
  }

  Future<Map<String, dynamic>> info() async {
    final client = HttpClient();
    try {
      final req = await client.getUrl(_http.replace(path: '/v1/info'));
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      return jsonDecode(text) as Map<String, dynamic>;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> register({
    required Identity identity,
    required LocalPreKeys preKeys,
    String? inviteCode,
  }) async {
    final body = {
      'inviteCode': inviteCode,
      'pin': identity.pin,
      'identitySignPub': bytesToB64(identity.sign.publicKey),
      'identityDhPub': bytesToB64(identity.dh.publicKey),
      'signedPreKey': preKeys.signed.toPublicJson(),
      'oneTimePreKeys': preKeys.oneTime.map((k) => k.toPublicJson()).toList(),
    };
    final client = HttpClient();
    try {
      final req = await client.postUrl(_http.replace(path: '/v1/register'));
      req.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
      req.write(jsonEncode(body));
      final res = await req.close();
      final text = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(text) as Map<String, dynamic>;
      if (res.statusCode >= 400 || decoded['registered'] != true) {
        throw StateError(decoded['error']?.toString() ?? 'register_failed');
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<void> connect(Identity identity) async {
    await disconnect();
    final channel = WebSocketChannel.connect(_ws);
    _channel = channel;
    final challenge = Completer<Map<String, dynamic>>();
    _sub = channel.stream.listen((event) {
      final msg = jsonDecode(event as String) as Map<String, dynamic>;
      if (!challenge.isCompleted && msg['type'] == 'challenge') {
        challenge.complete(msg);
      }
      if (msg['type'] == 'auth_ok') {
        connected = true;
        turn = msg['turn'] as Map<String, dynamic>?;
        iceTransportPolicy = msg['iceTransportPolicy'] as String? ?? 'relay';
      }
      _messages.add(msg);
    }, onDone: () {
      connected = false;
    }, onError: (_) {
      connected = false;
    });
    final ch = await challenge.future.timeout(const Duration(seconds: 8));
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final nonce = ch['nonce'] as String;
    final signature = bytesToB64(
      await signBytes(identity, authChallengeMessage(identity.pin, timestamp, nonce)),
    );
    channel.sink.add(jsonEncode({
      'type': 'auth',
      'pin': identity.pin,
      'timestamp': timestamp,
      'nonce': nonce,
      'signature': signature,
    }));
    final result = await messages
        .firstWhere((m) => m['type'] == 'auth_ok' || m['type'] == 'error')
        .timeout(const Duration(seconds: 8));
    if (result['type'] != 'auth_ok') {
      throw StateError(result['error']?.toString() ?? 'auth_failed');
    }
  }

  Future<PreKeyBundlePublic> fetchBundle(String pin) async {
    final waiter = messages.firstWhere(
      (m) => m['type'] == 'bundle' || (m['type'] == 'error' && (m['pin'] == pin || m['error'] == 'not_found')),
    );
    send({'type': 'fetch_bundle', 'pin': pin});
    final msg = await waiter.timeout(const Duration(seconds: 8));
    if (msg['type'] != 'bundle') throw StateError('contact_not_found');
    return PreKeyBundlePublic.fromJson(msg);
  }

  void sendEnvelope({required String id, required String to, required String blob}) {
    send({'type': 'send', 'id': id, 'to': to, 'blob': blob});
  }

  void ack(String id) => send({'type': 'ack', 'id': id});

  void chatDelete(String peer) => send({'type': 'chat_delete', 'peer': peer});

  void send(Map<String, dynamic> msg) {
    _channel?.sink.add(jsonEncode(msg));
  }

  Future<void> disconnect() async {
    connected = false;
    await _sub?.cancel();
    _sub = null;
    await _channel?.sink.close();
    _channel = null;
  }
}
