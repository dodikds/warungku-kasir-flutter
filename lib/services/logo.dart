import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Perkecil gambar pilihan pengguna menjadi PNG yang cukup untuk struk.
Future<Uint8List> shrinkLogo(Uint8List image, {int max = 384}) async {
  final decoded = await _decode(image, max, max);
  try {
    return (await decoded.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  } finally {
    decoded.dispose();
  }
}

/// Perintah ESC/POS untuk mencetak logo di tengah kertas.
Future<List<int>> logoEscPos(Uint8List image) async {
  final decoded = await _decode(image, 256, 160);
  final width = decoded.width, height = decoded.height;
  final rgba = (await decoded.toByteData())!.buffer.asUint8List();
  decoded.dispose();

  // Kecerahan di atas latar putih; warna rgba sudah dikalikan alpha.
  final light = Float64List(width * height);
  for (var i = 0; i < light.length; i++) {
    light[i] = .299 * rgba[i * 4] + .587 * rgba[i * 4 + 1] + .114 * rgba[i * 4 + 2] + 255 - rgba[i * 4 + 3];
  }
  // Printer hanya hitam-putih: sebar selisihnya ke titik sekitar (Floyd-Steinberg).
  final stride = (width + 7) ~/ 8;
  final bits = Uint8List(stride * height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final i = y * width + x;
      final black = light[i] < 128;
      if (black) bits[y * stride + x ~/ 8] |= 0x80 >> (x % 8);
      final error = light[i] - (black ? 0 : 255);
      if (x + 1 < width) light[i + 1] += error * 7 / 16;
      if (y + 1 < height) {
        if (x > 0) light[i + width - 1] += error * 3 / 16;
        light[i + width] += error * 5 / 16;
        if (x + 1 < width) light[i + width + 1] += error / 16;
      }
    }
  }
  return [
    0x1B, 0x61, 1, // rata tengah
    0x1D, 0x76, 0x30, 0, stride % 256, stride ~/ 256, height % 256, height ~/ 256, ...bits,
    0x0A, 0x1B, 0x61, 0, // kembali rata kiri
  ];
}

Future<ui.Image> _decode(Uint8List bytes, int maxWidth, int maxHeight) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(bytes),
    getTargetSize: (w, h) {
      final scale = math.min(1, math.min(maxWidth / w, maxHeight / h));
      return ui.TargetImageSize(width: math.max(1, (w * scale).round()), height: math.max(1, (h * scale).round()));
    },
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}
