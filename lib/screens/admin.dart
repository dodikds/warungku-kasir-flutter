import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api.dart';
import '../core/dates.dart';
import '../core/money.dart';
import '../core/theme.dart';
import '../providers.dart';
import '../widgets/form.dart';

typedef _Page = ({List<Map<String, dynamic>> invoices, int total});

/// Tagihan semua toko; kuncinya kata pencarian.
final _adminInvoicesProvider = FutureProvider.autoDispose.family<_Page, String>((ref, query) async {
  final res = await ref.read(apiProvider).dio.get<Map<String, dynamic>>('admin/invoices', queryParameters: {'q': query});
  final invoices = [for (final i in res.data!['data'] as List) Map<String, dynamic>.from(i as Map)];
  return (invoices: invoices, total: res.data!['total'] as int? ?? invoices.length);
});

String _date(Object? iso) {
  if (iso is! String) return '-';
  final d = DateTime.parse(iso).toLocal();
  return '${d.day} ${shortMonth(d)} ${d.year}, ${clock(d)}';
}

/// Konfirmasi pembayaran langganan semua toko. Khusus admin platform.
class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});

  @override
  ConsumerState<AdminScreen> createState() => _AdminState();
}

class _AdminState extends ConsumerState<AdminScreen> {
  final _input = TextEditingController();
  String _query = '';

  /// Id tagihan yang sedang dikonfirmasi.
  int? _busy;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _search() {
    FocusScope.of(context).unfocus();
    final q = _input.text.trim();
    if (q == _query) {
      ref.invalidate(_adminInvoicesProvider(q));
    } else {
      setState(() => _query = q);
    }
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _confirm(Map<String, dynamic> i) async {
    final replaced = i['status'] == 'cancelled';
    final shop = _shop(i);
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Uang sudah masuk?'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (replaced) ...[
              const Text('PERHATIAN: tagihan ini sudah diganti dengan tagihan lain. Lanjutkan hanya bila pelanggan memang mentransfer untuk nomor ini.', style: TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
            ],
            Text('Pastikan ${rp(i['amount'] as int)} dari $shop (${i['code']}) sudah masuk ke rekening.'),
            const SizedBox(height: 12),
            Text('Masa aktif toko langsung bertambah ${i['months']} bulan.'),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sudah masuk')),
        ],
      ),
    );
    if (yes != true || !mounted || _busy != null) return;
    setState(() => _busy = i['id'] as int);
    try {
      await ref.read(apiProvider).dio.post<void>('admin/invoices/${i['id']}/confirm', data: {'replaced': replaced});
      if (mounted) _toast('Langganan $shop diperpanjang.');
    } catch (e) {
      if (mounted) _toast(Api.message(e));
    }
    if (!mounted) return;
    setState(() => _busy = null);
    // Dimuat ulang juga saat gagal, karena status di server mungkin sudah berubah.
    ref.invalidate(_adminInvoicesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final page = ref.watch(_adminInvoicesProvider(_query));
    final data = page.valueOrNull;
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent, title: const Text('Konfirmasi Pembayaran', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink))),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(_adminInvoicesProvider(_query).future).then((_) {}, onError: (_) {}),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            TextField(
              controller: _input,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: formDecoration('Nomor invoice atau nama toko', suffix: IconButton(onPressed: _search, tooltip: 'Cari', icon: const Icon(Icons.search, color: C.teal))),
            ),
            const SizedBox(height: 14),
            if (page.hasError && !page.isLoading)
              Column(children: [Text(Api.message(page.error!), textAlign: TextAlign.center, style: formText), FormLink('Coba lagi', onTap: () => ref.invalidate(_adminInvoicesProvider(_query)))])
            else if (data == null)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
            else ...[
              if (data.invoices.isEmpty) const Padding(padding: EdgeInsets.all(28), child: Text('Tidak ada tagihan.', textAlign: TextAlign.center, style: formText)),
              for (final i in data.invoices) ...[
                _Card(i, key: ValueKey(i['id']), busy: _busy == i['id'], onConfirm: _busy == null ? () => _confirm(i) : null),
                const SizedBox(height: 12),
              ],
              if (data.total > data.invoices.length)
                Text('Menampilkan ${data.invoices.length} dari ${data.total} tagihan, mulai dari yang terbaru. Gunakan pencarian untuk tagihan lainnya.', textAlign: TextAlign.center, style: formText),
            ],
          ],
        ),
      ),
    );
  }
}

String _shop(Map<String, dynamic> i) => (i['tenant'] as Map?)?['name'] as String? ?? 'Toko terhapus';

class _Card extends StatelessWidget {
  const _Card(this.invoice, {super.key, required this.busy, required this.onConfirm});

  final Map<String, dynamic> invoice;
  final bool busy;
  final VoidCallback? onConfirm;

  @override
  Widget build(BuildContext context) {
    final i = invoice;
    final (label, ink, fill) = switch (i['status']) {
      'paid' => ('Lunas', formGreen, C.tint),
      'cancelled' => ('Diganti', C.sub, C.bg),
      _ => ('Belum lunas', C.amberInk, C.amber),
    };

    Widget row(String name, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2.5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 4, child: Text(name, style: const TextStyle(fontSize: 13.5, color: C.sub))),
            const SizedBox(width: 10),
            Expanded(flex: 6, child: Text(value, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: C.ink))),
          ]),
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(_shop(i), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: C.ink))),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(10)),
            child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ink)),
          ),
        ]),
        const SizedBox(height: 2),
        SelectableText(i['code'] as String, style: formText),
        const SizedBox(height: 8),
        Text(rp(i['amount'] as int), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: C.ink)),
        const SizedBox(height: 8),
        row('Paket', '${i['months']} bulan'),
        row('Dibuat', _date(i['created_at'])),
        row('Aktif sampai', _date((i['tenant'] as Map?)?['active_until'])),
        if (i['status'] != 'paid') ...[
          const SizedBox(height: 12),
          FilledButton(
            onPressed: onConfirm,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: Text(busy ? 'Memproses...' : (i['status'] == 'cancelled' ? 'Tetap konfirmasi' : 'Konfirmasi lunas')),
          ),
        ],
      ]),
    );
  }
}
