import 'dart:typed_data';

/// Tiny original looping GIF encoder for ARK8 drawer cards. No third-party art.
Uint8List encodeLoopingGif({
  required int width,
  required int height,
  required List<List<int>> frames,
  required List<int> paletteRgb,
  int delayCs = 12,
}) {
  final out = BytesBuilder();
  out.add('GIF89a'.codeUnits);
  _u16(out, width);
  _u16(out, height);
  final colorCount = paletteRgb.length ~/ 3;
  var bits = 1;
  while ((1 << bits) < colorCount) {
    bits++;
  }
  final tableSize = 1 << bits;
  out.addByte(0xF0 | (bits - 1));
  out.addByte(0);
  out.addByte(0);
  for (var i = 0; i < tableSize; i++) {
    if (i < colorCount) {
      out.addByte(paletteRgb[i * 3]);
      out.addByte(paletteRgb[i * 3 + 1]);
      out.addByte(paletteRgb[i * 3 + 2]);
    } else {
      out.add([0, 0, 0]);
    }
  }
  out.add([0x21, 0xFF, 0x0B]);
  out.add('NETSCAPE2.0'.codeUnits);
  out.add([0x03, 0x01, 0x00, 0x00, 0x00]);
  for (final frame in frames) {
    out.add([0x21, 0xF9, 0x04, 0x00]);
    _u16(out, delayCs);
    out.add([0x00, 0x00]);
    out.addByte(0x2C);
    _u16(out, 0);
    _u16(out, 0);
    _u16(out, width);
    _u16(out, height);
    out.addByte(0);
    final minCode = bits < 2 ? 2 : bits;
    out.addByte(minCode);
    final lzw = _lzw(frame, minCode);
    var offset = 0;
    while (offset < lzw.length) {
      final n = (lzw.length - offset).clamp(0, 255);
      out.addByte(n);
      out.add(lzw.sublist(offset, offset + n));
      offset += n;
    }
    out.addByte(0);
  }
  out.addByte(0x3B);
  return out.toBytes();
}

void _u16(BytesBuilder out, int value) {
  out.addByte(value & 0xFF);
  out.addByte((value >> 8) & 0xFF);
}

List<int> _lzw(List<int> indexes, int minCodeSize) {
  final clear = 1 << minCodeSize;
  final end = clear + 1;
  var codeSize = minCodeSize + 1;
  var nextCode = end + 1;
  final dict = <String, int>{};
  void reset() {
    dict.clear();
    codeSize = minCodeSize + 1;
    nextCode = end + 1;
  }

  reset();
  final bits = <int>[];
  void emit(int code) {
    for (var i = 0; i < codeSize; i++) {
      bits.add((code >> i) & 1);
    }
  }

  emit(clear);
  if (indexes.isEmpty) {
    emit(end);
  } else {
    var w = '${indexes.first}';
    for (var i = 1; i < indexes.length; i++) {
      final k = indexes[i];
      final wk = '$w,$k';
      if (dict.containsKey(wk)) {
        w = wk;
      } else {
        emit(w.contains(',') ? dict[w]! : int.parse(w));
        dict[wk] = nextCode++;
        if (nextCode == (1 << codeSize) + 1 && codeSize < 12) {
          codeSize++;
        }
        if (nextCode >= 4096) {
          emit(clear);
          reset();
        }
        w = '$k';
      }
    }
    emit(w.contains(',') ? dict[w]! : int.parse(w));
    emit(end);
  }
  final bytes = <int>[];
  for (var i = 0; i < bits.length; i += 8) {
    var b = 0;
    for (var j = 0; j < 8 && i + j < bits.length; j++) {
      b |= bits[i + j] << j;
    }
    bytes.add(b);
  }
  return bytes;
}

class Ark8GifCard {
  const Ark8GifCard({required this.id, required this.bytes});
  final String id;
  final Uint8List bytes;
}

List<Ark8GifCard>? _cachedGifs;

List<Ark8GifCard> ark8GifCards() => _cachedGifs ??= [
      Ark8GifCard(id: 'pulse', bytes: _orbGif(const [0x0B, 0x0D, 0x11], const [0xE2, 0xA2, 0x3B])),
      Ark8GifCard(id: 'tide', bytes: _orbGif(const [0x14, 0x18, 0x20], const [0x7D, 0xD3, 0xFC])),
      Ark8GifCard(id: 'ember', bytes: _orbGif(const [0x1A, 0x1F, 0x29], const [0xE8, 0xA0, 0x6A])),
      Ark8GifCard(id: 'halo', bytes: _orbGif(const [0x0B, 0x0D, 0x11], const [0xF3, 0xF5, 0xF8])),
    ];

Uint8List _orbGif(List<int> bg, List<int> accent) {
  const w = 48;
  const h = 48;
  final palette = <int>[
    ...bg,
    ...accent,
    0xF3, 0xF5, 0xF8,
    0x25, 0x2C, 0x38,
  ];
  final frames = <List<int>>[];
  for (var f = 0; f < 6; f++) {
    final pixels = List<int>.filled(w * h, 0);
    final cx = 24 + (f - 2.5) * 1.4;
    final cy = 24 + ((f % 3) - 1) * 1.6;
    final radius = 10.0 + (f % 3);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final dx = x - cx;
        final dy = y - cy;
        final d = dx * dx + dy * dy;
        if (d < radius * radius) {
          pixels[y * w + x] = 1;
        } else if (d < (radius + 3) * (radius + 3)) {
          pixels[y * w + x] = 2;
        } else if (x == 0 || y == 0 || x == w - 1 || y == h - 1) {
          pixels[y * w + x] = 3;
        }
      }
    }
    frames.add(pixels);
  }
  return encodeLoopingGif(width: w, height: h, frames: frames, paletteRgb: palette);
}
