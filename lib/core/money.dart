/// Semua uang dalam Rupiah bulat (int).
String rp(num value) {
  final s = value.round().abs().toString();
  final b = StringBuffer(value < 0 ? '-Rp' : 'Rp');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// Harus sama persis dengan SaleService di server.
int taxOf(int base, num percent) => (base * (percent * 100).round() + 5000) ~/ 10000;

/// Bentuk pendek untuk grafik: 0, 50 rb, 1,2 jt, 3 M.
String rpShort(num value) {
  final v = value.abs();
  final sign = value < 0 ? '-' : '';
  String cut(num n) => n.toStringAsFixed(n < 100 ? 1 : 0).replaceFirst(RegExp(r'\.0$'), '').replaceFirst('.', ',');
  if (v < 1000) return '$sign${v.round()}';
  // Batas 999.500 mencegah "1000 rb" akibat pembulatan.
  if (v < 999500) return '$sign${cut(v / 1000)} rb';
  if (v < 999500000) return '$sign${cut(v / 1000000)} jt';
  return '$sign${cut(v / 1000000000)} M';
}
