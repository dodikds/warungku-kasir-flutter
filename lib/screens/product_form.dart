import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api.dart';
import '../core/money.dart';
import '../core/theme.dart';
import '../models.dart';
import '../providers.dart';
import '../widgets/form.dart';
import 'scanner.dart';

typedef _Category = ({int id, String name});

final _categoriesProvider = FutureProvider.autoDispose<List<_Category>>((ref) async {
  final res = await ref.read(apiProvider).dio.get<List<dynamic>>('categories');
  return [for (final c in res.data!) (id: c['id'] as int, name: c['name'] as String)];
});

/// Angka dengan titik ribuan saat diketik: 15000 menjadi 15.000.
class _Thousands extends TextInputFormatter {
  const _Thousands(this.maxDigits);

  final int maxDigits;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue value) {
    final digits = value.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > maxDigits) return old;
    final text = digits.isEmpty ? '' : rp(int.parse(digits)).substring(2);
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Formulir produk baru, atau mengubah [initial]. Menutup dengan [Product] yang tersimpan.
class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.initial});

  /// Produk dari server yang diubah; null untuk produk baru.
  final Map<String, dynamic>? initial;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormState();
}

class _ProductFormState extends ConsumerState<ProductFormScreen> {
  static const _fields = ['name', 'sell_price', 'buy_price', 'stock', 'min_stock', 'sku', 'barcode'];

  late final _text = {for (final f in _fields) f: TextEditingController(text: _start(f))};
  final _focus = {for (final f in _fields) f: FocusNode()};
  final _errors = <String, String>{};
  late int? _category = widget.initial?['category_id'] as int?;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  bool get _editing => widget.initial != null;

  /// Isi awal kolom, dengan titik ribuan untuk angka.
  String _start(String field) => switch (widget.initial?[field]) { null => '', final num n => rp(n).substring(2), final v => '$v' };

  bool get _dirty => _category != widget.initial?['category_id'] || _fields.any((f) => _text[f]!.text.trim() != _start(f));

  int? _number(String field) => int.tryParse(_text[field]!.text.replaceAll('.', ''));

  String? _string(String field) => _text[field]!.text.trim().isEmpty ? null : _text[field]!.text.trim();

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  void _showErrors(Map<String, String> errors) {
    setState(() => _errors
      ..clear()
      ..addAll(errors));
    final first = _fields.firstWhere(errors.containsKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus[first]!.requestFocus();
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    final errors = {
      if (_string('name') == null) 'name': 'Isi nama produk.',
      if (_number('sell_price') == null) 'sell_price': 'Isi harga jual.',
    };
    if (errors.isNotEmpty) return _showErrors(errors);
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final dio = ref.read(apiProvider).dio;
      final form = {
        'name': _string('name'),
        'category_id': _category,
        'sku': _string('sku'),
        'barcode': _string('barcode'),
        'sell_price': _number('sell_price'),
        'buy_price': _number('buy_price') ?? 0,
        // Stok produk lama hanya berubah lewat Tambah Stok, supaya tercatat.
        if (!_editing) 'stock': _number('stock') ?? 0,
        'min_stock': _number('min_stock') ?? 0,
      };
      final res = _editing ? await dio.put<Map<String, dynamic>>('products/${widget.initial!['id']}', data: form) : await dio.post<Map<String, dynamic>>('products', data: form);
      final product = Product.fromMap(res.data!);
      final db = ref.read(dbProvider);
      await (_editing ? db.updateProduct(product) : db.putProduct(product));
      ref.read(revisionProvider.notifier).state++;
      if (mounted) Navigator.pop(context, product);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      final data = e is DioException ? e.response?.data : null;
      final sent = data is Map && data['errors'] is Map ? data['errors'] as Map : const {};
      final known = {for (final f in _fields) if (sent[f] is List) f: (sent[f] as List).first.toString()};
      known.isEmpty ? _toast(Api.message(e)) : _showErrors(known);
    }
  }

  Future<void> _leave() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Buang isian?'),
        content: Text(_editing ? 'Perubahan produk belum disimpan.' : 'Produk ini belum disimpan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Lanjut mengisi')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Buang')),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.pop(context);
  }

  Future<void> _scan() async {
    final code = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScannerScreen()));
    if (code != null && mounted) setState(() => _text['barcode']!.text = code);
  }

  Future<void> _newCategory() async {
    var typed = '';
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Kategori baru'),
        content: TextField(
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          inputFormatters: [LengthLimitingTextInputFormatter(100)],
          decoration: formDecoration('Misalnya: Minuman'),
          onChanged: (v) => typed = v.trim(),
          onSubmitted: (_) => Navigator.pop(c, typed),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, typed), child: const Text('Tambah')),
        ],
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    try {
      final res = await ref.read(apiProvider).dio.post<Map<String, dynamic>>('categories', data: {'name': name});
      ref.invalidate(_categoriesProvider);
      await ref.read(_categoriesProvider.future);
      if (mounted) setState(() => _category = res.data!['id'] as int);
    } catch (e) {
      if (mounted) _toast(Api.message(e));
    }
  }

  Widget _input(String field, String label, String hint, {String? note, String? help, int max = 64, int? digits, String? prefix, Widget? suffix}) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: LabeledField(
          label,
          note: note,
          help: help,
          TextField(
            key: ValueKey(field),
            controller: _text[field],
            focusNode: _focus[field],
            enabled: !_busy,
            autocorrect: false,
            keyboardType: digits == null ? null : TextInputType.number,
            textCapitalization: field == 'name' ? TextCapitalization.words : TextCapitalization.none,
            textInputAction: field == 'barcode' ? TextInputAction.done : TextInputAction.next,
            inputFormatters: [digits == null ? LengthLimitingTextInputFormatter(max) : _Thousands(digits)],
            onChanged: (_) => setState(() => _errors.remove(field)),
            decoration: formDecoration(hint, error: _errors[field], suffix: suffix).copyWith(prefixText: prefix),
          ),
        ),
      );

  Widget _pair(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);

  Widget _categoryField() {
    final categories = ref.watch(_categoriesProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: LabeledField(
        'Kategori',
        note: '(opsional)',
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          categories.when(
            skipLoadingOnReload: true,
            loading: () => InputDecorator(isEmpty: true, decoration: formDecoration('Memuat kategori...', enabled: false)),
            error: (e, _) => InputDecorator(
              isEmpty: true,
              decoration: formDecoration('Kategori gagal dimuat', enabled: false, suffix: FormLink('Coba lagi', onTap: () => ref.invalidate(_categoriesProvider))),
            ),
            data: (all) => DropdownButtonFormField<int?>(
              key: ValueKey(('kategori', _category, all.length)),
              initialValue: _category,
              isExpanded: true,
              decoration: formDecoration(''),
              items: [
                const DropdownMenuItem(value: null, child: Text('Tanpa kategori')),
                for (final c in all) DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: _busy ? null : (v) => setState(() => _category = v),
            ),
          ),
          FormLink('+ Kategori baru', onTap: _busy ? null : _newCategory),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final buy = _number('buy_price') ?? 0;
    final sell = _number('sell_price');
    final profit = sell == null || buy == 0 ? null : sell - buy;
    return PopScope(
      canPop: !_dirty && !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _leave();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(_editing ? 'Ubah Produk' : 'Tambah Produk', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink)),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _input('name', 'Nama Produk', 'Misalnya: Kopi Susu', max: 150),
            _pair(
              _input('sell_price', 'Harga Jual', '0', digits: 12, prefix: 'Rp '),
              _input('buy_price', 'Harga Modal', '0', digits: 12, prefix: 'Rp '),
            ),
            if (profit != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Text(
                  profit < 0 ? 'Harga jual di bawah modal, rugi ${rp(-profit)} per barang.' : 'Untung ${rp(profit)} per barang.',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: profit < 0 ? const Color(0xFFB91C1C) : formGreen),
                ),
              ),
            if (_editing)
              _input('min_stock', 'Batas Menipis', '0', digits: 7, help: 'Stok diubah lewat tombol Tambah Stok.')
            else
              _pair(
                _input('stock', 'Stok Awal', '0', digits: 7),
                _input('min_stock', 'Batas Menipis', '0', digits: 7),
              ),
            _categoryField(),
            _input('sku', 'SKU', 'Kode barang', note: '(opsional)'),
            _input('barcode', 'Barcode', 'Ketik atau scan', note: '(opsional)', suffix: IconButton(onPressed: _busy ? null : _scan, tooltip: 'Scan barcode', icon: const Icon(Icons.qr_code_scanner, color: formGreen))),
          ]),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 14 + MediaQuery.viewInsetsOf(context).bottom),
            child: GradientButton(_editing ? 'Simpan Perubahan' : 'Simpan Produk', busy: _busy, onPressed: _save),
          ),
        ),
      ),
    );
  }
}
