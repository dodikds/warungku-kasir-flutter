import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/money.dart';
import '../core/theme.dart';
import '../models.dart';
import '../providers.dart';
import '../widgets/menu.dart';
import 'product_detail.dart';
import 'product_form.dart';
import 'scanner.dart';

/// Di bawah atau sama dengan jumlah ini dianggap stok menipis.
const _lowStockLimit = 5;

final _listProvider = FutureProvider.autoDispose.family<List<Product>, (String, bool)>((ref, arg) {
  ref.watch(revisionProvider);
  return ref.watch(dbProvider).products(arg.$1, arg.$2);
});

final _allProductsProvider = FutureProvider.autoDispose<List<Product>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(dbProvider).products();
});

/// Item pada menu Aksi.
class _Action {
  const _Action(this.title, this.subtitle, this.icon);

  final String title;
  final String subtitle;
  final IconData icon;
}

const _actions = <_Action>[
  _Action('Import', 'masukkan banyak produk dari Excel', Icons.description_outlined),
  _Action('Kategori', 'atur kelompok produk', Icons.category_outlined),
  _Action('Ubah harga', 'banyak produk sekaligus', Icons.price_change_outlined),
  _Action('Katalog', 'gambar dan harga untuk pelanggan', Icons.menu_book_outlined),
  _Action('Stok', 'stok tiap outlet', Icons.warehouse_outlined),
  _Action('Daftar harga', 'harga jual per outlet', Icons.sell_outlined),
  _Action('Supplier', 'tempat membeli barang', Icons.groups_outlined),
  _Action('Penerimaan Stok', 'catat barang yang masuk', Icons.shopping_cart_outlined),
];

/// Halaman Produk: ringkasan stok, daftar produk, dan menu Aksi.
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key, this.title = 'Produk', this.lowestStockFirst = false});

  final String title;
  final bool lowestStockFirst;

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsState();
}

class _ProductsState extends ConsumerState<ProductsScreen> {
  final _search = TextEditingController();
  bool _stockSort = false;
  bool _lowOnly = false;

  @override
  void initState() {
    super.initState();
    _stockSort = widget.lowestStockFirst;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final code = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScannerScreen()));
    if (code != null && mounted) setState(() => _search.text = code);
  }

  Future<void> _add() async {
    final product = await Navigator.push<Product>(context, MaterialPageRoute(builder: (_) => const ProductFormScreen()));
    if (product == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${product.name} ditambahkan.')));
  }

  void _openPage(String title, String subtitle, IconData icon) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => _ActionPage(title: title, subtitle: subtitle, icon: icon)));
  }

  @override
  Widget build(BuildContext context) {
    final who = ref.watch(authProvider).valueOrNull;
    final shop = who?.shopName ?? '-';
    final role = who?.user['role'];
    final async = ref.watch(_allProductsProvider);

    return Scaffold(
      backgroundColor: C.bg,
      // Kasir tidak berhak menambah produk di server.
      floatingActionButton: role != 'owner' && role != 'admin'
          ? null
          : Padding(
              // Naikkan di atas bilah navigasi beranda, yang menutupi bagian bawah halaman ini.
              padding: EdgeInsets.only(bottom: math.max(0, MediaQuery.paddingOf(context).bottom - MediaQuery.viewPaddingOf(context).bottom)),
              child: FloatingActionButton.extended(
                backgroundColor: C.teal,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                icon: const Icon(Icons.add),
                label: const Text('Tambah Produk', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                onPressed: _add,
              ),
            ),
      body: SafeArea(
        child: async.when(
          skipLoadingOnReload: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (all) => _content(all, shop),
        ),
      ),
    );
  }

  Widget _content(List<Product> all, String shop) {
    final q = _search.text.trim();
    final ql = q.toLowerCase();

    var items = all
        .where((p) =>
            ql.isEmpty ||
            p.name.toLowerCase().contains(ql) ||
            (p.sku ?? '').toLowerCase().contains(ql) ||
            (p.barcode ?? '') == q)
        .toList();
    if (_lowOnly) items = items.where((p) => p.stock > 0 && p.stock <= _lowStockLimit).toList();
    items.sort((a, b) => _stockSort && a.stock != b.stock ? a.stock.compareTo(b.stock) : a.name.compareTo(b.name));

    final lowCount = all.where((p) => p.stock > 0 && p.stock <= _lowStockLimit).length;
    final emptyCount = all.where((p) => p.stock <= 0).length;
    final stockValue = all.fold<int>(0, (s, p) => s + p.price * (p.stock > 0 ? p.stock : 0));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Header
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 16, 8),
        child: Row(children: [
          IconButton(onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.arrow_back, color: C.teal)),
          const Expanded(child: Text('Produk', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: C.ink))),
          _ActionMenu(onSelected: (a) => _openPage(a.title, a.subtitle, a.icon)),
        ]),
      ),

      // Semua di bawah judul ikut bergulir, supaya hasil pencarian tetap terlihat saat keyboard terbuka.
      Expanded(
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // Outlet aktif
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
                  child: Row(children: [
                    IconBox(Icons.storefront_outlined, ink: Colors.white, from: C.teal, to: C.tealLight, size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Outlet aktif', style: TextStyle(fontSize: 12.5, color: C.sub)),
                        Text(shop, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.ink)),
                      ]),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 12),

              // Ringkasan
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: _StatCard(label: 'Semua produk', value: '${all.length} produk', hint: 'Dari katalog lokal')),
                    const SizedBox(width: 10),
                    Expanded(child: _StatCard(label: 'Nilai stok', value: rp(stockValue), hint: 'menurut harga jual')),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: _StatCard(label: 'Stok menipis', value: '$lowCount produk', hint: 'stok $_lowStockLimit ke bawah')),
                    const SizedBox(width: 10),
                    Expanded(child: _StatCard(label: 'Stok habis', value: '$emptyCount produk', hint: 'tidak bisa dijual')),
                  ]),
                ]),
              ),
              const SizedBox(height: 12),

              // Tab
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: const Row(children: [
                  _TabLabel(text: 'Semua', count: null),
                ]),
              ),

              // Pencarian + filter + urutan
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(children: [
                  Expanded(
                    child: SearchBox(
                      controller: _search,
                      hint: 'Cari nama atau ...',
                      onChanged: (_) => setState(() {}),
                      suffix: IconButton(onPressed: _scan, icon: const Icon(Icons.qr_code_scanner), tooltip: 'Scan barcode'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _ToggleButton(
                    icon: Icons.filter_list,
                    tooltip: 'Stok menipis saja',
                    active: _lowOnly,
                    onTap: () => setState(() => _lowOnly = !_lowOnly),
                  ),
                  const SizedBox(width: 8),
                  _ToggleButton(
                    icon: Icons.sort,
                    tooltip: 'Urutkan stok terendah',
                    active: _stockSort,
                    onTap: () => setState(() => _stockSort = !_stockSort),
                  ),
                ]),
              ),
            ]),
          ),

          // Daftar
          if (items.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
                child: Text(
                  all.isEmpty ? 'Belum ada produk. Tarik ke bawah di Beranda untuk sinkron.' : 'Produk tidak ditemukan.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: C.sub),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: DecoratedSliver(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
                sliver: SliverList.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, color: C.line),
                  itemBuilder: (_, i) => InkWell(onTap: () => showProductDetail(context, items[i]), child: _ProductTile(product: items[i])),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              // Ruang di bawah supaya produk terakhir tidak tertutup tombol Tambah Produk.
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 90),
              child: Text('Menampilkan ${items.length} dari ${all.length} produk', style: const TextStyle(fontSize: 12.5, color: C.sub)),
            ),
          ),
        ]),
      ),
    ]);
  }
}

class _ActionMenu extends StatelessWidget {
  const _ActionMenu({required this.onSelected});

  final ValueChanged<_Action> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<_Action>(
        tooltip: 'Aksi',
        offset: const Offset(0, 46),
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        constraints: const BoxConstraints(minWidth: 290),
        onSelected: onSelected,
        itemBuilder: (_) => [
          for (final a in _actions)
            PopupMenuItem<_Action>(
              value: a,
              height: 64,
              child: Row(children: [
                IconBox(a.icon, size: 40),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(a.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.ink)),
                  Text(a.subtitle, style: const TextStyle(fontSize: 12.5, color: C.sub)),
                ]),
              ]),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Text('Aksi', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.teal)),
            SizedBox(width: 4),
            Icon(Icons.keyboard_arrow_down, color: C.teal, size: 20),
          ]),
        ),
      );
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.hint});

  final String label;
  final String value;
  final String hint;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 13, color: C.sub)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: C.ink)),
          const SizedBox(height: 2),
          Text(hint, style: const TextStyle(fontSize: 12, color: C.sub)),
        ]),
      );
}

class _TabLabel extends StatelessWidget {
  const _TabLabel({required this.text, this.count});

  final String text;
  final int? count;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.teal, width: 3))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.teal)),
          if (count != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: C.tint, borderRadius: BorderRadius.circular(10)),
              child: Text('$count', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.teal)),
            ),
          ],
        ]),
      );
}

class _ToggleButton extends StatelessWidget {
  const _ToggleButton({required this.icon, required this.tooltip, required this.active, required this.onTap});

  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: active ? C.tint : Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: active ? C.teal : C.line)),
              child: Icon(icon, color: active ? C.teal : C.sub),
            ),
          ),
        ),
      );
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final empty = p.stock <= 0;
    final initial = p.name.isEmpty ? '?' : p.name[0].toUpperCase();
    // Bukan ListTile: tinggi sisi kanannya dibatasi 56, tidak muat bila huruf ponsel diperbesar.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: C.tint, borderRadius: BorderRadius.circular(12)),
          child: Text(initial, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: C.teal)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.ink)),
            Text(p.sku ?? 'Tanpa SKU', style: const TextStyle(fontSize: 12.5, color: C.sub)),
          ]),
        ),
        const SizedBox(width: 10),
        Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          Text(rp(p.price), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: C.ink)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: empty ? const Color(0xFFFDE8E8) : const Color(0xFFEEF2F1), borderRadius: BorderRadius.circular(8)),
            child: Text(
              'Stok ${p.stock}',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: empty ? const Color(0xFFB91C1C) : C.sub),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// Halaman sementara untuk item menu Aksi.
class _ActionPage extends StatelessWidget {
  const _ActionPage({required this.title, required this.subtitle, required this.icon});

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg,
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              IconBox(icon, size: 64),
              const SizedBox(height: 16),
              Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: C.ink)),
              const SizedBox(height: 4),
              Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: C.sub)),
              const SizedBox(height: 16),
              const Text(
                'Fitur ini belum tersedia di aplikasi. Perlu endpoint server untuk data ini.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: C.sub),
              ),
            ]),
          ),
        ),
      );
}

class ProductList extends ConsumerWidget {
  const ProductList({super.key, required this.query, this.lowestStockFirst = false});

  final String query;
  final bool lowestStockFirst;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(_listProvider((query, lowestStockFirst))).when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) => items.isEmpty
            ? Center(child: Text(query.trim().isEmpty ? 'Belum ada produk. Tarik ke bawah di Beranda untuk sinkron.' : 'Produk tidak ditemukan.', textAlign: TextAlign.center))
            : ListView.separated(
                itemCount: items.length,
                separatorBuilder: (_, __) => const Divider(height: 1, color: C.line),
                itemBuilder: (_, i) {
                  final p = items[i];
                  return ListTile(
                    title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text([if (p.sku != null) p.sku!, 'Stok ${p.stock}'].join(' · '), style: TextStyle(color: p.stock <= 0 ? const Color(0xFFB91C1C) : C.sub)),
                    trailing: Text(rp(p.price), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  );
                },
              ),
      );
}
