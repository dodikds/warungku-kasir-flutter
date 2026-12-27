import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api.dart';
import '../core/dates.dart';
import '../core/money.dart';
import '../core/theme.dart';
import '../models.dart';
import '../providers.dart';
import '../widgets/form.dart';
import 'product_form.dart';

const _ink = Color(0xFF1B2430);
const _line = Color(0xFFECF0F0);
const _red = Color(0xFFB91C1C);

/// Data dari server: modal, kategori, penjualan, dan perubahan stok terakhir.
final _detailProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, id) async {
  ref.watch(revisionProvider);
  return (await ref.read(apiProvider).dio.get<Map<String, dynamic>>('products/$id')).data!;
});

/// Nama, harga, dan stok di perangkat; stoknya sudah dikurangi penjualan yang belum terkirim.
final _localProvider = FutureProvider.autoDispose.family<Product?, int>((ref, id) {
  ref.watch(revisionProvider);
  return ref.watch(dbProvider).product(id);
});

String _movement(String type) => switch (type) {
      'sale' => 'terjual',
      'void' => 'batal jual',
      'purchase' => 'pembelian',
      'return' => 'retur beli',
      'in' => 'stok masuk',
      'out' => 'stok keluar',
      'opname' => 'hitung ulang',
      'initial' => 'stok awal',
      _ => type,
    };

String _signed(int n) => n > 0 ? '+$n' : '$n';

String _time(Object? iso) {
  final d = DateTime.parse(iso! as String).toLocal();
  return '${d.day} ${shortMonth(d)}${d.year == DateTime.now().year ? '' : ' ${d.year}'}, ${two(d.hour)}:${two(d.minute)}';
}

/// Rincian singkat dari bawah layar, dibuka dengan mengetuk produk di daftar.
Future<void> showProductDetail(BuildContext context, Product product) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      clipBehavior: Clip.antiAlias,
      builder: (sheet) => FractionallySizedBox(
        heightFactor: .92,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 12, 4),
            child: Row(children: [
              const Expanded(child: Text('Rincian Produk', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _ink))),
              IconButton(onPressed: () => Navigator.pop(sheet), tooltip: 'Tutup', icon: const Icon(Icons.close, size: 28, color: _ink)),
            ]),
          ),
          Expanded(child: _Body(product)),
          _Buttons(
            product,
            onFull: () {
              final navigator = Navigator.of(sheet)..pop();
              navigator.push(MaterialPageRoute<void>(builder: (_) => ProductDetailScreen(product)));
            },
          ),
        ]),
      ),
    );

/// Halaman penuh dari tombol "Lihat lengkap".
class ProductDetailScreen extends StatelessWidget {
  const ProductDetailScreen(this.product, {super.key});

  final Product product;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        appBar: _bar('Rincian Lengkap'),
        body: _Body(product, full: true),
        bottomNavigationBar: _Buttons(product),
      );
}

AppBar _bar(String title) => AppBar(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      title: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _ink)),
    );

class _Body extends ConsumerWidget {
  const _Body(this.initial, {this.full = false});

  final Product initial;
  final bool full;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(_localProvider(initial.id)).valueOrNull ?? initial;
    final detail = ref.watch(_detailProvider(initial.id));
    final d = detail.valueOrNull;
    final tax = ref.watch(authProvider).valueOrNull?.taxPercent ?? 0;
    final code = p.barcode ?? p.sku;
    final buy = d?['buy_price'] as int?;
    final minStock = d?['min_stock'] as int? ?? 0;
    final movements = d?['movements'] as List?;
    final sold = d?['sold_30_days'] as Map?;
    final empty = p.stock <= 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 6, children: [
          Container(
            margin: const EdgeInsets.only(left: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(color: empty ? const Color(0xFFFDE8E8) : const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(20)),
            child: Text(empty ? 'Stok habis' : 'Dijual', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: empty ? _red : const Color(0xFF166534))),
          ),
          if (code != null) _CopyCode(code),
        ]),
        const SizedBox(height: 10),
        Padding(padding: const EdgeInsets.only(left: 4), child: Text(rp(p.price), style: const TextStyle(fontSize: 30, height: 1.2, fontWeight: FontWeight.w700, color: _ink))),
        Padding(padding: const EdgeInsets.only(left: 4, top: 2), child: Text(p.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _ink))),
        const SizedBox(height: 14),
        const Divider(height: 1, color: _line),
        const SizedBox(height: 14),
        if (d == null && detail.hasError)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('Sebagian rincian belum termuat. ${Api.message(detail.error!)}', style: formText),
              FormLink('Coba lagi', onTap: () => ref.invalidate(_detailProvider(initial.id))),
            ]),
          ),
        _Card([
          if (d == null) ('Harga modal', detail.isLoading ? 'Memuat...' : '-', null) else if (buy != null) ('Harga modal', buy == 0 ? 'Belum diisi' : rp(buy), null),
          if (buy != null && buy > 0) ('Untung per barang', '${rp(p.price - buy)}${p.price > 0 ? ' · ${_percent(p.price - buy, p.price)}' : ''}', p.price < buy ? _red : null),
          if (d != null) ('Kategori', d['category'] as String? ?? 'Tanpa kategori', null),
          ('Pajak', tax > 0 ? '${'$tax'.replaceFirst(RegExp(r'\.0$'), '').replaceFirst('.', ',')}%' : 'Tidak', tax > 0 ? null : C.sub),
          ('Stok', '${p.stock} pcs', empty || (minStock > 0 && p.stock <= minStock) ? _red : null),
          if (full) ...[
            if (d != null) ('Batas stok menipis', minStock == 0 ? 'Belum diatur' : '$minStock pcs', null),
            if (buy != null && buy > 0) ('Nilai stok (modal)', rp(buy * (p.stock > 0 ? p.stock : 0)), null),
            ('SKU', p.sku ?? '-', null),
            ('Barcode', p.barcode ?? '-', null),
          ],
        ]),
        if (full && d != null) ...[
          const _Title('Penjualan 30 hari terakhir'),
          _Card([
            ('Terjual', '${sold?['qty'] ?? 0} pcs', null),
            ('Omzet', rp(sold?['total'] as num? ?? 0), null),
          ]),
        ],
        if (movements != null) ...[
          const _Title('Stok terakhir'),
          if (movements.isEmpty)
            const Padding(padding: EdgeInsets.only(left: 4), child: Text('Belum ada perubahan stok.', style: formText))
          else
            _Card([
              for (final m in movements) ('${_time(m['created_at'])}, ${_movement(m['type'] as String)}', _signed(m['qty'] as int), C.sub),
            ]),
        ],
        if (full && d != null) ...[
          const _Title('Catatan'),
          _Card([
            ('Ditambahkan', _time(d['created_at']), null),
            ('Terakhir diubah', _time(d['updated_at']), null),
          ]),
        ],
      ]),
    );
  }

  static String _percent(int part, int whole) => '${(part * 100 / whole).toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '').replaceFirst('.', ',')}%';
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(4, 22, 4, 10), child: Text(text, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: _ink)));
}

/// Kotak berisi baris (judul, nilai, warna nilai).
class _Card extends StatelessWidget {
  const _Card(this.rows);

  final List<(String, String, Color?)> rows;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: _line)),
        child: LayoutBuilder(
          builder: (_, box) => Column(children: [
          for (final (i, (label, value, color)) in rows.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: _line))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(label, style: const TextStyle(fontSize: 14.5, color: Color(0xFF5B6673)))),
                const SizedBox(width: 12),
                // Nilai rata kanan selebar isinya; sisanya untuk judul.
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .58),
                  child: Text(value, textAlign: TextAlign.right, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: color ?? _ink)),
                ),
              ]),
            ),
          ]),
        ),
      );
}

class _CopyCode extends StatefulWidget {
  const _CopyCode(this.code);

  final String code;

  @override
  State<_CopyCode> createState() => _CopyCodeState();
}

class _CopyCodeState extends State<_CopyCode> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Salin kode',
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: C.line)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _copy,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text(widget.code, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, letterSpacing: .4, color: Color(0xFF5B6673)))),
                const SizedBox(width: 8),
                Icon(_copied ? Icons.check : Icons.copy_outlined, size: 15, color: _copied ? formGreen : const Color(0xFF5B6673)),
              ]),
            ),
          ),
        ),
      );
}

/// Tombol di bawah rincian. Kasir hanya mendapat "Lihat lengkap".
class _Buttons extends ConsumerWidget {
  const _Buttons(this.product, {this.onFull});

  final Product product;
  final VoidCallback? onFull;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(authProvider).valueOrNull?.user['role'];
    final manage = role == 'owner' || role == 'admin';
    final detail = ref.watch(_detailProvider(product.id)).valueOrNull;
    if (!manage && onFull == null) return const SizedBox.shrink();

    void push(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    Widget button(String text, VoidCallback? onTap) => Expanded(
          child: OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              foregroundColor: C.teal,
              side: BorderSide(color: onTap == null ? C.line : C.tealLight),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, height: 1.2, fontWeight: FontWeight.w600)),
          ),
        );

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        padding: const EdgeInsets.only(top: 11, bottom: 16),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.line))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (manage)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                button('Riwayat\nStok', () => push(StockHistoryScreen(product))),
                const SizedBox(width: 10),
                button('Tambah\nStok', () => _addStock(context, product)),
                const SizedBox(width: 10),
                // Formulir butuh modal dan kategori dari server.
                button('Ubah\nProduk', detail == null ? null : () => push(ProductFormScreen(initial: detail))),
              ]),
            ),
          if (onFull != null) ...[
            if (manage) const SizedBox(height: 10),
            FilledButton(
              onPressed: onFull,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: const Text('Lihat lengkap', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            ),
          ],
        ]),
      ),
    );
  }
}

Future<void> _addStock(BuildContext context, Product product) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => _AddStock(product),
    );

class _AddStock extends ConsumerStatefulWidget {
  const _AddStock(this.product);

  final Product product;

  @override
  ConsumerState<_AddStock> createState() => _AddStockState();
}

class _AddStockState extends ConsumerState<_AddStock> {
  final _qty = TextEditingController();
  final _note = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final qty = int.tryParse(_qty.text) ?? 0;
    if (qty < 1) return setState(() => _error = 'Isi jumlah barang yang masuk.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiProvider).dio.post<void>('stock-adjustments', data: {
        'mode': 'in',
        'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
        'items': [
          {'product_id': widget.product.id, 'qty': qty},
        ],
      });
      await ref.read(dbProvider).addStock(widget.product.id, qty);
      ref.read(revisionProvider.notifier).state++;
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = Api.message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final stock = (ref.watch(_localProvider(widget.product.id)).valueOrNull ?? widget.product).stock;
    final qty = int.tryParse(_qty.text) ?? 0;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Tambah Stok', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _ink)),
        const SizedBox(height: 4),
        Text(widget.product.name, style: formText),
        const SizedBox(height: 18),
        LabeledField(
          'Jumlah Masuk',
          help: qty > 0 ? 'Stok $stock menjadi ${stock + qty} pcs.' : 'Stok sekarang $stock pcs.',
          TextField(
            key: const ValueKey('jumlah'),
            controller: _qty,
            autofocus: true,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            onChanged: (_) => setState(() => _error = null),
            decoration: formDecoration('0', error: _error),
          ),
        ),
        const SizedBox(height: 16),
        LabeledField(
          'Catatan',
          note: '(opsional)',
          TextField(
            key: const ValueKey('catatan'),
            controller: _note,
            enabled: !_busy,
            inputFormatters: [LengthLimitingTextInputFormatter(255)],
            onSubmitted: (_) => _save(),
            decoration: formDecoration('Misalnya: belanja di grosir'),
          ),
        ),
        const SizedBox(height: 20),
        GradientButton('Simpan Stok', busy: _busy, onPressed: _save),
      ]),
    );
  }
}

/// Semua perubahan stok satu produk, dari yang terbaru.
class StockHistoryScreen extends ConsumerStatefulWidget {
  const StockHistoryScreen(this.product, {super.key});

  final Product product;

  @override
  ConsumerState<StockHistoryScreen> createState() => _StockHistoryState();
}

class _StockHistoryState extends ConsumerState<StockHistoryScreen> {
  final _rows = <Map<String, dynamic>>[];
  int _page = 0;
  int _last = 1;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(apiProvider).dio.get<Map<String, dynamic>>('stock-movements', queryParameters: {'product_id': widget.product.id, 'page': _page + 1});
      // Mutasi baru menggeser halaman; lewati yang sudah tampil.
      final seen = {for (final r in _rows) r['id']};
      _rows.addAll([for (final r in res.data!['data'] as List) if (!seen.contains(r['id'])) Map<String, dynamic>.from(r as Map)]);
      _page++;
      _last = res.data!['last_page'] as int;
    } catch (e) {
      _error = Api.message(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _tile(Map<String, dynamic> m) {
    final qty = m['qty'] as int;
    final type = _movement(m['type'] as String);
    final info = [_time(m['created_at']), if (m['user'] is Map) (m['user'] as Map)['name'], if (m['note'] != null) m['note']].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(type[0].toUpperCase() + type.substring(1), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: _ink)),
            const SizedBox(height: 2),
            Text(info, style: const TextStyle(fontSize: 12.5, color: C.sub)),
          ]),
        ),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(_signed(qty), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: qty < 0 ? _red : formGreen)),
          const SizedBox(height: 2),
          Text('sisa ${m['balance']}', style: const TextStyle(fontSize: 12.5, color: C.sub)),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        appBar: _bar('Riwayat Stok'),
        body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 10), child: Text(widget.product.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: C.sub))),
          for (final m in _rows) ...[const Divider(height: 1, color: _line), _tile(m)],
          if (_busy)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(children: [Text(_error!, textAlign: TextAlign.center, style: formText), FormLink('Coba lagi', onTap: _load)]),
            )
          else if (_rows.isEmpty)
            const Padding(padding: EdgeInsets.all(24), child: Text('Belum ada perubahan stok.', textAlign: TextAlign.center, style: formText))
          else if (_page < _last)
            Center(child: FormLink('Muat lebih banyak', onTap: _load)),
        ]),
      );
}
