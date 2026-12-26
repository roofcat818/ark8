import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../crypto/crypto.dart';

const Duration kRelayTimeout = Duration(seconds: 45);
const Duration kLookupTimeout = Duration(seconds: 20);
const Duration kRelayAuthTimeout = Duration(seconds: 12);

class RelayClient {
  RelayClient({required this.baseUrl});

  final String baseUrl;
  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  final _inbox = <Map<String, dynamic>>[];
  final _waiters = <void Function()>[];
  Stream<Map<String, dynamic>> get messages => _messages.stream;
  bool connected = false;
  bool _closing = false;
  Map<String, dynamic>? turn;
  String iceTransportPolicy = 'all';
  void Function()? onDisconnect;

  Uri get _http => Uri.parse(baseUrl);
  Uri get _ws {
    final u = Uri.parse(baseUrl);
    final scheme = u.scheme == 'https' ? 'wss' : 'ws';
    return u.replace(scheme: scheme, path: '/v1/ws');
  }

  HttpClient _client({Duration timeout = kRelayTimeout}) {
    final client = HttpClient();
    client.connectionTimeout = timeout;
    client.idleTimeout = timeout;
    return client;
  }

  void _emit(Map<String, dynamic> msg) {
    _inbox.add(msg);
    if (!_messages.isClosed) _messages.add(msg);
    final waiters = List<void Function()>.from(_waiters);
    _waiters.clear();
    for (final waiter in waiters) {
      waiter();
    }
  }

  Future<Map<String, dynamic>> _waitFor(
    bool Function(Map<String, dynamic> msg) match, {
    Duration timeout = kRelayTimeout,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      final index = _inbox.indexWhere(match);
      if (index >= 0) return _inbox.removeAt(index);
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) {
        throw TimeoutException('relay_timeout', timeout);
      }
      final gate = Completer<void>();
      _waiters.add(() {
        if (!gate.isCompleted) gate.complete();
      });
      try {
        await gate.future.timeout(left);
      } on TimeoutException {
        throw TimeoutException('relay_timeout', timeout);
      }
    }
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
          throw StateError('${res.statusCode}:${decoded['error'] ?? 'register_failed'}');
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
    _closing = false;
    _inbox.clear();
    final channel = WebSocketChannel.connect(_ws);
    _channel = channel;
    _sub = channel.stream.listen((event) {
      final msg = jsonDecode(event as String) as Map<String, dynamic>;
      if (msg['type'] == 'auth_ok') {
        connected = true;
        turn = msg['turn'] as Map<String, dynamic>?;
        iceTransportPolicy = msg['iceTransportPolicy'] as String? ?? 'all';
      }
      _emit(msg);
    }, onDone: () {
      final wasConnected = connected;
      connected = false;
      if (!_closing && wasConnected) onDisconnect?.call();
    }, onError: (_) {
      final wasConnected = connected;
      connected = false;
      if (!_closing && wasConnected) onDisconnect?.call();
    });
    final ch = await _waitFor((m) => m['type'] == 'challenge', timeout: kRelayAuthTimeout);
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
    final result = await _waitFor(
      (m) => m['type'] == 'auth_ok' || m['type'] == 'error',
      timeout: kRelayAuthTimeout,
    );
    if (result['type'] != 'auth_ok') {
      throw StateError(result['error']?.toString() ?? 'auth_failed');
    }
    connected = true;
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
        throw StateError('${res.statusCode}:${decoded['error'] ?? 'alias_failed'}');
      }
      return decoded;
    } finally {
      client.close(force: true);
    }
  }

  Future<PreKeyBundlePublic> fetchBundleHttp(String pin) async {
    final client = _client(timeout: kLookupTimeout);
    try {
      final req = await client
          .getUrl(_http.replace(path: '/v1/bundles/${Uri.encodeComponent(pin)}'))
          .timeout(kLookupTimeout);
      final res = await req.close().timeout(kLookupTimeout);
      final text = await res.transform(utf8.decoder).join().timeout(kLookupTimeout);
      final decoded = jsonDecode(text) as Map<String, dynamic>;
      if (res.statusCode == 404 || decoded['error'] == 'not_found') {
        throw StateError('contact_not_found');
      }
      if (res.statusCode >= 400) {
        throw StateError(decoded['error']?.toString() ?? 'contact_not_found');
      }
      final bundle = PreKeyBundlePublic.fromJson(decoded);
      await verifyBundle(bundle);
      return bundle;
    } finally {
      client.close(force: true);
    }
  }

  Future<PreKeyBundlePublic> fetchBundle(String pin) async {
    try {
      return await fetchBundleHttp(pin);
    } catch (httpError) {
      if (connected != true) rethrow;
      send({'type': 'fetch_bundle', 'pin': pin});
      final msg = await _waitFor(
        (m) => m['type'] == 'bundle' || (m['type'] == 'error' && (m['pin'] == pin || m['error'] == 'not_found')),
        timeout: kLookupTimeout,
      );
      if (msg['type'] != 'bundle') {
        if (httpError is StateError) rethrow;
        throw StateError('contact_not_found');
      }
      final bundle = PreKeyBundlePublic.fromJson(msg);
      await verifyBundle(bundle);
      return bundle;
    }
  }

  void sendEnvelope({required String id, required String to, required String blob}) {
    send({'type': 'send', 'id': id, 'to': to, 'blob': blob});
  }

  void ack(String id) => send({'type': 'ack', 'id': id});

  void chatDelete(String peer) => send({'type': 'chat_delete', 'peer': peer});

  void send(Map<String, dynamic> msg) {
    _channel?.sink.add(jsonEncode(msg));
  }

  void forgetInbox(Map<String, dynamic> msg) {
    _inbox.remove(msg);
  }

  Future<void> drainInbox(Future<void> Function(Map<String, dynamic> msg) handler) async {
    final pending = _inbox.where((m) => m['type'] == 'envelope' || m['type'] == 'delivered' || m['type'] == 'chat_delete' || m['type'] == 'pair_wiped').toList();
    _inbox.removeWhere((m) => m['type'] == 'envelope' || m['type'] == 'delivered' || m['type'] == 'chat_delete' || m['type'] == 'pair_wiped');
    for (final msg in pending) {
      await handler(msg);
    }
  }

  Future<void> disconnect() async {
    _closing = true;
    connected = false;
    await _sub?.cancel();
    _sub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _inbox.clear();
  }
}
