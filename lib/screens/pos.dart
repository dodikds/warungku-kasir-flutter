import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/money.dart';
import '../providers.dart';
import 'checkout.dart';
import 'history.dart';
import 'scanner.dart';
import 'settings.dart';

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosState();
}

class _PosState extends ConsumerState<PosScreen> {
  // Kata cari disimpan di provider, jadi kolomnya harus ikut saat layar dibuka lagi.
  late final _search = TextEditingController(text: ref.read(searchProvider));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toast(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _sync() async {
    final message = await ref.read(syncingProvider.notifier).run();
    if (message != null) _toast(message);
  }

  Future<void> _scan() async {
    final code = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScannerScreen()));
    if (code == null) return;
    final product = await ref.read(dbProvider).byCode(code);
    if (product == null) {
      _toast('Barcode $code tidak ditemukan.');
    } else {
      ref.read(cartProvider.notifier).add(product);
    }
  }

  void _open(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final who = ref.watch(authProvider).valueOrNull;
    if (who == null) return const SizedBox.shrink();
    final products = ref.watch(productsProvider);
    final cart = ref.watch(cartProvider);
    final syncing = ref.watch(syncingProvider);
    final count = cart.lines.fold<int>(0, (s, l) => s + l.qty);

    return Scaffold(
      appBar: AppBar(title: Text(who.shopName), actions: [
        IconButton(onPressed: syncing ? null : _sync, icon: const Icon(Icons.sync), tooltip: 'Sinkronkan'),
        IconButton(onPressed: () => _open(const HistoryScreen()), icon: const Icon(Icons.receipt_long), tooltip: 'Riwayat'),
        IconButton(onPressed: () => _open(const SettingsScreen()), icon: const Icon(Icons.settings), tooltip: 'Pengaturan'),
      ]),
      body: Column(children: [
        if (syncing) const LinearProgressIndicator(),
        if (!who.isActive)
          const ColoredBox(color: Color(0xFFFEE2E2), child: Padding(padding: EdgeInsets.all(8), child: Text('Masa aktif habis. Perpanjang lewat website.'))),
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
            controller: _search,
            onChanged: (v) => ref.read(searchProvider.notifier).state = v,
            decoration: InputDecoration(
              hintText: 'Cari nama atau kode produk',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(onPressed: _scan, icon: const Icon(Icons.qr_code_scanner), tooltip: 'Scan barcode'),
            ),
          ),
        ),
        Expanded(
          child: products.when(
            skipLoadingOnReload: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (items) => items.isEmpty
                ? const Center(child: Text('Tidak ada produk. Tekan sinkron.'))
                : GridView.builder(
                    padding: const EdgeInsets.all(8),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 200, mainAxisExtent: 116, crossAxisSpacing: 8, mainAxisSpacing: 8),
                    itemCount: items.length,
                    itemBuilder: (_, i) {
                      final p = items[i];
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => ref.read(cartProvider.notifier).add(p),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Expanded(child: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis)),
                              Text(rp(p.price), style: const TextStyle(fontWeight: FontWeight.bold)),
                              Text('Stok ${p.stock}', style: Theme.of(context).textTheme.bodySmall),
                            ]),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: FilledButton(
            onPressed: cart.lines.isEmpty ? null : () => _open(const CheckoutScreen()),
            child: Text(cart.lines.isEmpty ? 'Keranjang kosong' : 'Bayar · $count item · ${rp(cart.total(who.taxPercent))}'),
          ),
        ),
      ),
    );
  }
}
