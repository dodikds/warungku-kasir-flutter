import 'dart:convert';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api.dart';
import '../core/theme.dart';
import '../models.dart';
import '../providers.dart';
import '../services/logo.dart';
import '../services/printer.dart';
import '../widgets/region_picker.dart';
import 'settings.dart';

const _border = Color(0xFFDFE5E8);
const _label = TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: C.ink);
const _note = TextStyle(fontSize: 14, height: 1.45, color: C.sub);

/// Ambil gambar dari galeri; di-override saat uji.
final pickImageProvider = Provider<Future<Uint8List?> Function()>((ref) => () async {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024);
      return file?.readAsBytes();
    });

/// Ubah Toko: identitas usaha, struk, pembayaran, tampilan, dan stok. Khusus pemilik.
class ShopScreen extends ConsumerStatefulWidget {
  const ShopScreen({super.key, required this.onMenu});

  /// Buka menu samping setelah halaman ini ditutup.
  final VoidCallback onMenu;

  @override
  ConsumerState<ShopScreen> createState() => _ShopState();
}

class _ShopState extends ConsumerState<ShopScreen> {
  static const _tabs = ['Toko', 'Struk', 'Pembayaran', 'Tampilan', 'Stok'];
  static const _levels = [('Provinsi', 'Prov '), ('Kota', ''), ('Kecamatan', 'Kec '), ('Kelurahan', 'Kel ')];

  late final TextEditingController _name, _phone, _email, _address, _footer, _tax;
  late final _texts = [_name, _phone, _email, _address, _footer, _tax];
  late final List<Region> _regions;
  late String _type;
  late int _width;
  late bool _oversell;
  late bool _full;
  late Map<String, Object?> _saved;

  /// Logo pilihan baru yang belum disimpan.
  Uint8List? _newLogo;
  bool _removeLogo = false;
  int _tab = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final who = ref.read(authProvider).valueOrNull!;
    final t = who.tenant;
    TextEditingController text(Object? v) => TextEditingController(text: v as String? ?? '')..addListener(() => setState(() {}));
    final tax = who.taxPercent;
    _name = text(t['name']);
    _phone = text(t['phone'] ?? who.user['phone']);
    _email = text(t['email'] ?? who.user['email']);
    _address = text(t['address']);
    _footer = text(t['receipt_footer']);
    _tax = text('${tax == tax.toInt() ? tax.toInt() : tax}'.replaceAll('.', ','));
    _regions = Region.path(t['region_code'] as String?, t['region'] as String?);
    _type = t['business_type'] as String? ?? 'shop';
    _width = who.receiptWidth;
    _oversell = t['allow_negative_stock'] == true;
    _full = (ref.read(homePrefsProvider).valueOrNull ?? const HomePrefs()).full;
    _saved = _form;
  }

  @override
  void dispose() {
    for (final c in _texts) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, Object?> get _form => {
        'name': _name.text.trim(),
        'business_type': _type,
        'phone': _phone.text.trim(),
        'email': _email.text.trim(),
        'address': _address.text.trim(),
        'village_code': _regions.isEmpty ? null : _regions.last.code,
        'receipt_footer': _footer.text.trim(),
        'receipt_width': _width,
        'tax_percent': num.tryParse(_tax.text.replaceAll(',', '.')),
        'allow_negative_stock': _oversell,
        'full': _full,
      };

  bool get _dirty => _newLogo != null || _removeLogo || !mapEquals(_form, _saved);

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Isian pertama yang salah: nomor tab dan pesannya.
  (int, String)? _problem(Map<String, Object?> f) {
    final email = f['email']! as String;
    final tax = f['tax_percent'] as num?;
    if (f['name'] == '') return (0, 'Nama toko wajib diisi.');
    if (email.isNotEmpty && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) return (0, 'Email toko tidak valid.');
    if (_regions.isNotEmpty && _regions.length < 4) return (0, 'Pilih ${_levels[_regions.length].$1.toLowerCase()} dulu.');
    if (tax == null || tax < 0 || tax > 100) return (2, 'Pajak harus antara 0 dan 100.');
    return null;
  }

  Future<void> _save() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final form = _form;
    if (_problem(form) case (final tab, final message)) {
      setState(() => _tab = tab);
      return _toast(message);
    }
    setState(() => _busy = true);
    try {
      await ref.read(authProvider.notifier).saveShop({
        for (final MapEntry(:key, :value) in form.entries)
          // Wilayah hanya dikirim bila diganti; tampilan menu tersimpan di perangkat.
          if (key != 'full' && (key != 'village_code' || value != _saved[key])) key: value == '' ? null : value,
        if (_newLogo != null) 'logo_image': base64Encode(_newLogo!) else if (_removeLogo) 'logo_image': null,
      });
      await ref.read(homePrefsProvider.notifier).save(full: _full);
      if (!mounted) return;
      setState(() {
        _saved = form;
        _newLogo = null;
        _removeLogo = false;
      });
      _toast('Perubahan toko disimpan.');
    } catch (e) {
      if (mounted) _toast(Api.message(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Tutup halaman; bertanya dulu bila ada perubahan yang belum disimpan.
  Future<bool> _leave() async {
    if (_busy) return false;
    if (_dirty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Buang perubahan?'),
          content: const Text('Perubahan toko belum disimpan.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Lanjut mengubah')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Buang')),
          ],
        ),
      );
      if (discard != true) return false;
    }
    if (!mounted) return false;
    Navigator.pop(context);
    return true;
  }

  Future<void> _pickRegion(int level) async {
    final picked = await pickRegion(context, _levels[level].$1, level == 0 ? '' : _regions[level - 1].code);
    if (picked == null || !mounted || (level < _regions.length && _regions[level].code == picked.code)) return;
    setState(() => _regions
      ..length = level
      ..add(picked));
  }

  Future<void> _pickLogo() async {
    try {
      final image = await ref.read(pickImageProvider)();
      if (image == null) return;
      final logo = await shrinkLogo(image);
      if (mounted) {
        setState(() {
          _newLogo = logo;
          _removeLogo = false;
        });
      }
    } catch (_) {
      if (mounted) _toast('Gambar tidak bisa dibaca. Coba gambar lain.');
    }
  }

  // ---- Bagian tampilan ----

  Widget _field(String label, Widget child, {String? help}) => Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(label, style: _label),
          const SizedBox(height: 7),
          child,
          if (help != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(help, style: _note)),
        ]),
      );

  Widget _input(String label, TextEditingController c, {TextInputType? keyboard, int max = 150, int lines = 1, String? help, String? suffix, List<TextInputFormatter> formatters = const []}) {
    const border = OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(6)), borderSide: BorderSide(color: _border));
    return _field(
      label,
      help: help,
      TextField(
        key: ValueKey(label),
        controller: c,
        enabled: !_busy,
        keyboardType: keyboard,
        minLines: lines,
        maxLines: lines,
        inputFormatters: [LengthLimitingTextInputFormatter(max), ...formatters],
        style: const TextStyle(fontSize: 16, color: C.ink),
        decoration: InputDecoration(
          suffixText: suffix,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          border: border,
          enabledBorder: border,
          disabledBorder: border,
          focusedBorder: border.copyWith(borderSide: const BorderSide(color: C.teal, width: 1.6)),
        ),
      ),
    );
  }

  Widget _choices<T>(Map<T, String> options, T value, ValueChanged<T> onPick) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final MapEntry(key: option, value: text) in options.entries)
          ChoiceChip(
            label: Text(text),
            selected: option == value,
            showCheckmark: false,
            onSelected: _busy ? null : (_) => setState(() => onPick(option)),
            labelPadding: const EdgeInsets.symmetric(horizontal: 9),
            padding: const EdgeInsets.symmetric(vertical: 9),
            shape: const StadiumBorder(),
            side: BorderSide(color: option == value ? C.teal : _border),
            backgroundColor: const Color(0xFFF4F5F5),
            selectedColor: C.teal,
            labelStyle: TextStyle(fontFamily: 'Figtree', fontSize: 14, fontWeight: FontWeight.w500, color: option == value ? Colors.white : C.sub),
          ),
      ]);

  Widget _regionField(int i) {
    final (label, prefix) = _levels[i];
    final open = i <= _regions.length && !_busy;
    final chosen = i < _regions.length;
    return _field(
      label,
      Semantics(
        button: true,
        enabled: open,
        child: Material(
          color: i <= _regions.length ? Colors.white : const Color(0xFFF4F5F5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6), side: const BorderSide(color: _border)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey(label),
            onTap: open ? () => _pickRegion(i) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
              child: Row(children: [
                Expanded(child: Text(chosen ? '$prefix${_regions[i].name}' : 'Pilih ${label.toLowerCase()}', style: TextStyle(fontSize: 14, color: chosen ? C.ink : C.sub))),
                const Icon(Icons.keyboard_arrow_down, size: 22, color: C.sub),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Uint8List? _logo() => _removeLogo ? null : _newLogo ?? ref.watch(logoProvider).valueOrNull;

  Widget _logoField() {
    final logo = _logo();
    return _field(
      'Logo Toko (Opsional)',
      help: 'Dicetak di struk.',
      Column(children: [
        if (logo != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Container(
                width: 72,
                height: 72,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(border: Border.all(color: _border), borderRadius: BorderRadius.circular(6)),
                child: Image.memory(logo, fit: BoxFit.contain, gaplessPlayback: true),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _newLogo = null;
                          _removeLogo = ref.read(authProvider).valueOrNull?.tenant['logo'] != null;
                        }),
                icon: const Icon(Icons.delete_outline, size: 19),
                label: const Text('Hapus logo'),
                style: TextButton.styleFrom(foregroundColor: const Color(0xFFBE123C)),
              ),
            ]),
          ),
        CustomPaint(
          foregroundPainter: const _Dashes(),
          child: Material(
            color: const Color(0xFFEBF2F2),
            borderRadius: BorderRadius.circular(8),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _busy ? null : _pickLogo,
              child: Container(
                constraints: const BoxConstraints(minHeight: 50),
                padding: const EdgeInsets.all(8),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.grid_view, size: 19, color: C.tealLight),
                  const SizedBox(width: 9),
                  Flexible(child: Text(logo == null ? 'Unggah Gambar' : 'Ganti Gambar', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.teal))),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _preview() {
    final logo = _logo();
    final text = Printer.lines({
      'shop': _name.text.trim(),
      'address': _address.text.trim(),
      'phone': _phone.text.trim(),
      'footer': _footer.text.trim(),
      'width': _width,
      'date': '2026-01-01 10:00',
      'uuid': 'contoh00',
      'items': [
        {'name': 'Contoh barang', 'qty': 2, 'price': 5000, 'total': 10000},
      ],
      'discount': 0,
      'tax': 0,
      'total': 10000,
      'paid': 10000,
      'change': 0,
    }).join('\n');
    return _field(
      'Contoh struk',
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(border: Border.all(color: _border), borderRadius: BorderRadius.circular(6)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(children: [
            if (logo != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Image.memory(logo, height: 64, gaplessPlayback: true)),
            Text(text, style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: C.ink)),
          ]),
        ),
      ),
    );
  }

  (String, String, List<Widget>) _section() => switch (_tab) {
        0 => (
            'Identitas Usaha',
            'Nama, telepon, alamat, dan logo tampil di struk.',
            [
              _input('Nama Toko', _name),
              _field('Jenis Usaha', _choices({'restaurant': 'Restoran', 'shop': 'Toko/Warung'}, _type, (v) => _type = v)),
              _input('No. Telepon (Whatsapp)', _phone, keyboard: TextInputType.phone, max: 30, formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ()-]'))]),
              _input('Email', _email, keyboard: TextInputType.emailAddress, max: 190),
              _logoField(),
              for (var i = 0; i < 4; i++) _regionField(i),
              _input('Alamat Lengkap', _address, max: 500, lines: 3, keyboard: TextInputType.multiline),
            ]
          ),
        1 => (
            'Struk',
            'Berlaku untuk transaksi berikutnya.',
            [
              _field('Lebar Kertas', _choices({58: '58 mm', 80: '80 mm'}, _width, (v) => _width = v)),
              _input('Catatan Kaki', _footer, max: 255, lines: 2, keyboard: TextInputType.multiline, help: 'Misalnya: Terima kasih sudah berbelanja.'),
              _preview(),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
                icon: const Icon(Icons.print_outlined),
                label: const Text('Pilih printer'),
              ),
            ]
          ),
        2 => (
            'Pembayaran',
            'Pajak ditambahkan ke total setiap transaksi baru.',
            [
              _input('Pajak', _tax, max: 6, suffix: '%', help: 'Isi 0 bila tidak memakai pajak.', keyboard: const TextInputType.numberWithOptions(decimal: true), formatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))]),
            ]
          ),
        3 => (
            'Tampilan',
            'Hanya berlaku di perangkat ini.',
            [
              _field('Pilihan Menu', _choices({true: 'Lengkap', false: 'Ringkas'}, _full, (v) => _full = v), help: 'Ringkas hanya menampilkan menu yang paling sering dipakai.'),
            ]
          ),
        _ => (
            'Stok',
            'Aturan saat stok barang habis.',
            [
              SwitchListTile(
                value: _oversell,
                onChanged: _busy ? null : (v) => setState(() => _oversell = v),
                contentPadding: EdgeInsets.zero,
                activeTrackColor: C.teal,
                title: const Text('Izinkan jual walau stok habis', style: _label),
                subtitle: const Text('Berlaku untuk kasir di website. Aplikasi selalu mengizinkan supaya tetap bisa berjualan tanpa internet.', style: _note),
              ),
            ]
          ),
      };

  Widget _tabBar() => Container(
        margin: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: _border)),
        child: LayoutBuilder(
          builder: (_, box) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: box.maxWidth),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                for (final (i, text) in _tabs.indexed)
                  Semantics(
                    selected: i == _tab,
                    button: true,
                    child: Material(
                      color: i == _tab ? C.teal : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          FocusScope.of(context).unfocus();
                          setState(() => _tab = i);
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          alignment: Alignment.center,
                          child: Text(text, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: i == _tab ? Colors.white : C.sub)),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final (title, subtitle, content) = _section();
    return PopScope(
      canPop: !_dirty && !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: C.bg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          titleSpacing: 4,
          leading: IconButton(onPressed: _leave, tooltip: 'Kembali', icon: const Icon(Icons.arrow_back_ios_new, size: 20, color: C.tealLight)),
          title: const Text('Ubah Toko', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink)),
          actions: [
            IconButton(
              onPressed: () async {
                if (await _leave()) widget.onMenu();
              },
              tooltip: 'Menu',
              icon: const Icon(Icons.menu, size: 27, color: C.tealLight),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: Column(children: [
          _tabBar(),
          Expanded(
            child: SingleChildScrollView(
              key: ValueKey(_tab),
              padding: const EdgeInsets.only(bottom: 24),
              child: Material(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.ink)),
                    const SizedBox(height: 6),
                    Text(subtitle, style: _note),
                    const SizedBox(height: 18),
                    ...content,
                    if (_tab == 1 || _tab == 4) const SizedBox(height: 16),
                  ]),
                ),
              ),
            ),
          ),
        ]),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
            boxShadow: [BoxShadow(color: Color(0x1414211F), blurRadius: 12, offset: Offset(0, -2))],
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: FilledButton(
                onPressed: _busy ? null : _save,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                child: Text(_busy ? 'Menyimpan...' : 'Simpan Perubahan', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bingkai putus-putus di sekeliling tombol unggah.
class _Dashes extends CustomPainter {
  const _Dashes();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = C.tealLight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)).deflate(.8));
    for (final m in path.computeMetrics()) {
      for (var at = 0.0; at < m.length; at += 7) {
        canvas.drawPath(m.extractPath(at, at + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => false;
}
