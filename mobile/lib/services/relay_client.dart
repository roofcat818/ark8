import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../crypto/crypto.dart';

const Duration kRelayTimeout = Duration(seconds: 45);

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

  HttpClient _client() {
    final client = HttpClient();
    client.connectionTimeout = kRelayTimeout;
    client.idleTimeout = kRelayTimeout;
    return client;
  }

  Future<Map<String, dynamic>> info() async {
    final client = _client();
    try {
      final req = await client.getUrl(_http.replace(path: '/v1/info')).timeout(kRelayTimeout);
      final res = await req.close().timeout(kRelayTimeout);
      final text = await res.transform(utf8.decoder).join().timeout(kRelayTimeout);
      return jsonDecode(text) as Map<String, dynamic>;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _signRequest(HttpClientRequest req, Identity identity, String method, String path, String body) async {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final hash = await bodyHashHex(body);
    final signature = bytesToB64(await signBytes(identity, signedRequestMessage(method, path, timestamp, hash)));
    req.headers.set('x-ark8-timestamp', '$timestamp');
    req.headers.set('x-ark8-signature', signature);
  }

  Future<void> register({
    required Identity identity,
    required LocalPreKeys preKeys,
    String? inviteCode,
  }) async {
    final body = jsonEncode({
      'inviteCode': inviteCode,
      'pin': identity.pin,
      'identitySignPub': bytesToB64(identity.sign.publicKey),
      'identityDhPub': bytesToB64(identity.dh.publicKey),
      'signedPreKey': preKeys.signed.toPublicJson(),
      'oneTimePreKeys': preKeys.oneTime.map((k) => k.toPublicJson()).toList(),
    });
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      final client = _client();
      try {
        final req = await client.postUrl(_http.replace(path: '/v1/register')).timeout(kRelayTimeout);
        req.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
        await _signRequest(req, identity, 'POST', '/v1/register', body);
        req.write(body);
        final res = await req.close().timeout(kRelayTimeout);
        final text = await res.transform(utf8.decoder).join().timeout(kRelayTimeout);
        final decoded = jsonDecode(text) as Map<String, dynamic>;
        if (res.statusCode >= 400 || decoded['registered'] != true) {
          throw StateError(decoded['error']?.toString() ?? 'register_failed');
        }
        return;
      } catch (e) {
        lastError = e;
        if (attempt == 2 || e is StateError) rethrow;
        await Future<void>.delayed(Duration(seconds: 2 * (attempt + 1)));
      } finally {
        client.close(force: true);
      }
    }
    throw lastError ?? StateError('register_failed');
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
    final ch = await challenge.future.timeout(kRelayTimeout);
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
        .timeout(kRelayTimeout);
    if (result['type'] != 'auth_ok') {
      throw StateError(result['error']?.toString() ?? 'auth_failed');
    }
  }

  Future<Map<String, dynamic>> registerAlias({
    required Identity identity,
    required String aliasPin,
  }) async {
    final body = jsonEncode({
      'pin': identity.pin,
      'aliasPin': aliasPin,
    });
    final client = _client();
    try {
      final req = await client.postUrl(_http.replace(path: '/v1/alias')).timeout(kRelayTimeout);
      req.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
      await _signRequest(req, identity, 'POST', '/v1/alias', body);
      req.write(body);
      final res = await req.close().timeout(kRelayTimeout);
      final text = await res.transform(utf8.decoder).join().timeout(kRelayTimeout);
      final decoded = jsonDecode(text) as Map<String, dynamic>;
      if (res.statusCode >= 400) {
        throw StateError(decoded['error']?.toString() ?? 'alias_failed');
      }
      return decoded;
    } finally {
      client.close(force: true);
    }
  }

  Future<PreKeyBundlePublic> fetchBundle(String pin) async {
    final waiter = messages.firstWhere(
      (m) => m['type'] == 'bundle' || (m['type'] == 'error' && (m['pin'] == pin || m['error'] == 'not_found')),
    );
    send({'type': 'fetch_bundle', 'pin': pin});
    final msg = await waiter.timeout(kRelayTimeout);
    if (msg['type'] != 'bundle') throw StateError('contact_not_found');
    final bundle = PreKeyBundlePublic.fromJson(msg);
    await verifyBundle(bundle);
    return bundle;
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
