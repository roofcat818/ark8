import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../crypto/gif_codec.dart';
import '../crypto/media.dart';

class GifChannelItem {
  GifChannelItem({
    required this.id,
    required this.title,
    required this.bytes,
    this.remoteUrl,
  });

  final String id;
  final String title;
  final Uint8List bytes;
  final String? remoteUrl;
}

class GifChannel {
  GifChannel({required this.relayUrl});
  final String relayUrl;

  Future<List<GifChannelItem>> trending() => _load('/v1/gifs/trending');

  Future<List<GifChannelItem>> search(String query) {
    final q = query.trim();
    if (q.isEmpty) return trending();
    return _load('/v1/gifs/search?q=${Uri.encodeQueryComponent(q)}');
  }

  List<GifChannelItem> fallbackPack() => [
        for (final card in ark8GifCards())
          GifChannelItem(id: 'fallback-${card.id}', title: card.id, bytes: card.bytes),
      ];

  Future<List<GifChannelItem>> _load(String path) async {
    final fallback = fallbackPack();
    try {
      final parsed = Uri.parse(path.startsWith('http') ? path : '${relayUrl.replaceAll(RegExp(r'/$'), '')}$path');
      final uri = parsed;
      final json = await _getJson(uri);
      final items = (json['items'] as List? ?? const []);
      final loaded = <GifChannelItem>[];
      for (final raw in items) {
        if (raw is! Map) continue;
        final url = raw['url'] as String?;
        if (url == null || url.isEmpty) continue;
        try {
          final bytes = await _download(url);
          assertGifPayload(bytes);
          loaded.add(GifChannelItem(
            id: raw['id'] as String? ?? url,
            title: raw['title'] as String? ?? 'GIF',
            bytes: bytes,
            remoteUrl: url,
          ));
        } catch (_) {}
      }
      if (loaded.isEmpty) return fallback;
      return [...loaded, ...fallback];
    } catch (_) {
      return fallback;
    }
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 8));
      final res = await req.close().timeout(const Duration(seconds: 8));
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode >= 400) throw StateError('gif_channel_${res.statusCode}');
      return jsonDecode(text) as Map<String, dynamic>;
    } finally {
      client.close(force: true);
    }
  }

  Future<Uint8List> _download(String remoteUrl) async {
    final media = Uri.parse(relayUrl).replace(
      path: '/v1/gifs/media',
      queryParameters: {'url': remoteUrl},
    );
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(media).timeout(const Duration(seconds: 10));
      final res = await req.close().timeout(const Duration(seconds: 12));
      final builder = BytesBuilder(copy: false);
      await for (final chunk in res) {
        builder.add(chunk);
      }
      if (res.statusCode >= 400) throw StateError('gif_media_${res.statusCode}');
      return builder.takeBytes();
    } finally {
      client.close(force: true);
    }
  }
}
