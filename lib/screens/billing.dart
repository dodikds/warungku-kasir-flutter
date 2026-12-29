import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api.dart';
import '../core/dates.dart';
import '../core/links.dart';
import '../core/money.dart';
import '../core/theme.dart';
import '../providers.dart';
import '../widgets/form.dart';
import '../widgets/nav_bar.dart';
import 'users.dart';

const _red = Color(0xFFDC2626);
const _head = TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: C.ink);
const _grey = TextStyle(fontSize: 13.5, color: C.sub);

class _Invoice {
  _Invoice(this.j);

  final Map<String, dynamic> j;

  int get id => j['id'] as int;
  String get code => j['code'] as String;
  int get months => j['months'] as int;
  int get amount => j['amount'] as int;
  bool get pending => j['status'] == 'pending';
  bool get paid => j['status'] == 'paid';
  bool get trial => j['method'] == 'trial';
  String? get paymentUrl => j['payment_url'] as String?;

  /// WhatsApp dengan format konfirmasi dari server.
  Uri get confirmUrl => j['confirm_url'] is String
      ? Uri.parse(j['confirm_url'] as String)
      : whatsAppUrl(supportWhatsApp, 'Halo, saya sudah transfer ${rp(amount)} untuk tagihan $code. Berikut bukti transfernya.');
  List<Map<String, dynamic>> get users => [for (final u in j['users'] as List? ?? const []) Map<String, dynamic>.from(u as Map)];

  String get title => trial ? 'Langganan awal' : 'Perpanjangan langganan';
  String get length => trial ? 'masa coba' : '$months bulan';
  String get detail => users.isEmpty ? length : '${users.length} pengguna, $length';
  String get status => pending ? 'Belum Lunas' : (paid ? 'Lunas' : 'Batal');
  String get method => switch (j['method']) { 'trial' => 'Masa coba gratis', 'manual' => 'Transfer bank', _ => 'Pembayaran online' };

  DateTime? date(String key) => j[key] == null ? null : DateTime.parse(j[key] as String).toLocal();

  String? get period {
    final a = date('period_start');
    final b = date('period_end');
    return a == null || b == null ? null : '${_short(a)} sampai ${_short(b)}';
  }

  /// Mencari di nomor, keterangan, dan nominal (dengan atau tanpa titik).
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    return '$code $title $detail $status ${rp(amount)} $amount'.toLowerCase().contains(q);
  }
}

String _short(DateTime d) => '${d.day} ${shortMonth(d)} ${d.year}';

final _billingProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final data = (await ref.read(apiProvider).dio.get<Map<String, dynamic>>('billing')).data!;
  // Masa aktif bisa baru diperpanjang; kasir memakainya untuk mengizinkan transaksi.
  await ref.read(authProvider.notifier).updateTenant(Map<String, dynamic>.from(data['tenant'] as Map));
  return data;
});

/// Tagihan dan langganan aplikasi. Hanya untuk pemilik.
class BillingScreen extends ConsumerStatefulWidget {
  const BillingScreen({super.key, required this.onMenu, required this.onTab});

  final VoidCallback onMenu;
  final ValueChanged<int> onTab;

  @override
  ConsumerState<BillingScreen> createState() => _BillingState();
}

class _BillingState extends ConsumerState<BillingScreen> {
  // Sepulang dari halaman pembayaran di browser, statusnya bisa sudah berubah.
  late final _lifecycle = AppLifecycleListener(onResume: () => ref.invalidate(_billingProvider));
  String _query = '';

  /// Tagihan yang halaman bayarnya sedang disiapkan.
  int? _paying;

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Minta halaman bayar yang masih berlaku ke server, lalu buka.
  Future<void> _pay(_Invoice i, String bank) async {
    if (_paying != null) return;
    setState(() => _paying = i.id);
    try {
      final res = await ref.read(apiProvider).dio.post<Map<String, dynamic>>('billing/${i.id}/pay');
      if (!mounted) return;
      ref.invalidate(_billingProvider);
      final fresh = _Invoice(res.data!);
      setState(() => _paying = null);
      await (fresh.paid ? Future<void>.sync(() => _toast('Tagihan ini sudah lunas.')) : _openPayment(fresh, bank));
    } catch (e) {
      if (mounted) _toast(Api.message(e));
    } finally {
      if (mounted) setState(() => _paying = null);
    }
  }

  Future<void> _openPayment(_Invoice i, String bank) async {
    final url = i.paymentUrl;
    if (url == null) return _sheet(_Transfer(i, bank));
    if (!await openLink(Uri.parse(url)) && mounted) _toast('Halaman pembayaran tidak bisa dibuka.');
  }

  Future<T?> _sheet<T>(Widget child) => showModalBottomSheet<T>(context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true, backgroundColor: Colors.white, builder: (_) => child);

  Future<void> _renew(Map<String, dynamic> data, List<_Invoice> pending) async {
    final plans = (data['plans'] as List).cast<Map<String, dynamic>>();
    final tenant = data['tenant'] as Map;
    final plan = await _sheet<Map<String, dynamic>>(_Renew(plans, DateTime.parse(tenant['active_until'] as String).toLocal(), tenant['plan_months'] as int?));
    if (plan == null || !mounted) return;
    final bank = data['bank_info'] as String;
    // Tagihan yang sama belum dibayar: pakai itu, jangan menumpuk.
    final same = pending.where((i) => i.months == plan['months'] && i.amount == plan['price']).firstOrNull;
    if (same != null) return _pay(same, bank);
    try {
      final res = await ref.read(apiProvider).dio.post<Map<String, dynamic>>('billing', data: {'months': plan['months']});
      if (!mounted) return;
      ref.invalidate(_billingProvider);
      await _openPayment(_Invoice(res.data!), bank);
    } catch (e) {
      if (mounted) _toast(Api.message(e));
    }
  }

  Widget _stat(String label, String value) => Expanded(
        child: _Box(
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 12, color: C.sub)),
            const SizedBox(height: 2),
            Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink)),
          ]),
        ),
      );

  Widget _link(String title, String subtitle, VoidCallback onTap) => _Box(
        onTap: onTap,
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: _head), const SizedBox(height: 2), Text(subtitle, style: _grey)])),
          const Icon(Icons.chevron_right, size: 20, color: C.teal),
        ]),
      );

  List<Widget> _content(Map<String, dynamic> data) {
    final all = [for (final i in data['invoices'] as List) _Invoice(Map<String, dynamic>.from(i as Map))];
    final pending = all.where((i) => i.pending).toList();
    final shown = all.where((i) => i.matches(_query)).toList();
    final tenant = data['tenant'] as Map;
    final until = DateTime.parse(tenant['active_until'] as String).toLocal();
    final active = until.isAfter(DateTime.now());
    const gap = SizedBox(height: 16);
    return [
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _stat('Pengguna aktif', '${data['active_users']}'),
          const SizedBox(width: 8),
          _stat(!active ? 'Berakhir pada' : (tenant['is_trial'] == true ? 'Masa coba sampai' : 'Aktif sampai'), _short(until)),
        ]),
      ),
      gap,
      _Box(
        border: pending.isEmpty ? C.line : _red,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Belum dibayar', style: _grey),
          const SizedBox(height: 4),
          Text(rp(pending.fold<int>(0, (s, i) => s + i.amount)), style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700, color: pending.isEmpty ? C.ink : _red)),
          const SizedBox(height: 4),
          Text(pending.isEmpty ? 'Tidak ada tagihan yang menunggu' : '${pending.length} tagihan menunggu pembayaran', style: _grey),
        ]),
      ),
      gap,
      _link('Perpanjang langganan', '${rp(data['price_monthly'] as int)} per bulan untuk satu toko', () => _renew(data, pending)),
      gap,
      _link('Kelola pengguna', 'Atur siapa saja yang bisa masuk', () async {
        await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const UsersScreen()));
        ref.invalidate(_billingProvider);
      }),
      gap,
      TextField(
        onChanged: (v) => setState(() => _query = v),
        decoration: const InputDecoration(
          hintText: 'Cari nomor invoice, keterangan, atau nominal',
          hintStyle: TextStyle(fontSize: 14.5, color: Color(0xFF6B7280)),
          suffixIcon: Icon(Icons.search, size: 21, color: C.sub),
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(4)), borderSide: BorderSide(color: Color(0xFFCBD5D3))),
        ),
      ),
      if (shown.isEmpty) Padding(padding: const EdgeInsets.all(28), child: Text(all.isEmpty ? 'Belum ada tagihan.' : 'Tagihan tidak ditemukan.', textAlign: TextAlign.center, style: _grey)),
      for (final i in shown) ...[
        gap,
        _InvoiceCard(
          i,
          key: ValueKey(i.id),
          busy: _paying == i.id,
          onPay: () => _pay(i, data['bank_info'] as String),
          onProof: () => _sheet<void>(_Proof(i, tenant['name'] as String)),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final billing = ref.watch(_billingProvider);
    final data = billing.valueOrNull;
    return Scaffold(
      extendBody: true,
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 4,
        leading: IconButton(onPressed: () => Navigator.pop(context), tooltip: 'Kembali', icon: const Icon(Icons.arrow_back_ios_new, size: 20, color: C.tealLight)),
        title: const Text('Tagihan Sistem', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink)),
        actions: [
          IconButton(
            onPressed: () {
              Navigator.pop(context);
              widget.onMenu();
            },
            tooltip: 'Menu',
            icon: const Icon(Icons.menu, size: 27, color: C.tealLight),
          ),
          const SizedBox(width: 6),
        ],
      ),
      // Tinggi menu bawah masuk ke padding karena extendBody, jadi kartu terakhir tidak tertutup.
      body: Builder(
        builder: (context) => RefreshIndicator(
          onRefresh: () => ref.refresh(_billingProvider.future).then((_) {}, onError: (_) {}),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16, 24, 16, 20 + MediaQuery.paddingOf(context).bottom),
            children: [
              if (data != null)
                ..._content(data)
              else if (billing.hasError)
                Column(children: [Text(Api.message(billing.error!), textAlign: TextAlign.center, style: _grey), FormLink('Coba lagi', onTap: () => ref.invalidate(_billingProvider))])
              else
                const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavBar(
        selected: -1,
        onSelect: (i) {
          Navigator.pop(context);
          widget.onTab(i);
        },
      ),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.child, this.padding = const EdgeInsets.all(16), this.border = C.line, this.onTap});

  final Widget child;
  final EdgeInsets padding;
  final Color border;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

/// Baris judul di kiri dan nilai rata kanan.
class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 5, child: Text(label, style: _grey)),
          const SizedBox(width: 10),
          Expanded(flex: 6, child: Text(value, textAlign: TextAlign.right, style: TextStyle(fontSize: 13.5, fontWeight: bold ? FontWeight.w600 : FontWeight.w500, color: C.ink))),
        ]),
      );
}

class _InvoiceCard extends StatefulWidget {
  const _InvoiceCard(this.invoice, {super.key, required this.busy, required this.onPay, required this.onProof});

  final _Invoice invoice;
  final bool busy;
  final VoidCallback onPay;
  final VoidCallback onProof;

  @override
  State<_InvoiceCard> createState() => _InvoiceCardState();
}

class _InvoiceCardState extends State<_InvoiceCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final i = widget.invoice;
    final due = i.date('due_at');
    const link = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.teal);
    final card = Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(i.code, style: const TextStyle(fontSize: 12, letterSpacing: .3, color: C.sub)),
        const SizedBox(height: 4),
        Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(rp(i.amount), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(color: i.pending ? _red : (i.paid ? const Color(0xFF0F766E) : const Color(0xFF64748B)), borderRadius: BorderRadius.circular(4)),
            child: Text(i.status, style: const TextStyle(fontSize: 14.5, color: Colors.white)),
          ),
        ]),
        const SizedBox(height: 6),
        Text(i.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.ink)),
        const SizedBox(height: 2),
        Text(i.detail, style: _grey),
        const SizedBox(height: 10),
        if (i.period != null) _Row('Periode layanan', i.period!, bold: true),
        _Row('Tanggal cetak tagihan', longDate(i.date('created_at')!)),
        if (due != null) _Row('Batas waktu pembayaran', longDate(due)),
        if (i.pending) ...[
          const SizedBox(height: 10),
          FilledButton(
            onPressed: widget.busy ? null : widget.onPay,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: Text(widget.busy ? 'Menyiapkan pembayaran...' : 'Bayar sekarang', style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
        const SizedBox(height: 10),
        if (i.users.isNotEmpty || i.paid) const Divider(height: 1, color: C.line),
        if (i.users.isNotEmpty)
          Semantics(
            button: true,
            expanded: _open,
            child: InkWell(
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  Expanded(child: Text('Rincian ${i.users.length} pengguna', style: link)),
                  Icon(_open ? Icons.expand_less : Icons.expand_more, size: 22, color: C.sub),
                ]),
              ),
            ),
          ),
        if (_open)
          for (final u in i.users) _Row(u['name'] as String, roleName(u['role'] as String?)),
        if (i.paid)
          InkWell(
            onTap: widget.onProof,
            child: const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('Lihat bukti bayar', style: link)),
          ),
      ]),
    );
    return _Box(
      padding: EdgeInsets.zero,
      child: i.pending ? DecoratedBox(decoration: const BoxDecoration(border: Border(left: BorderSide(color: _red, width: 4))), child: card) : card,
    );
  }
}

class _SheetBody extends StatelessWidget {
  const _SheetBody(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.ink)),
            const SizedBox(height: 14),
            ...children,
          ]),
        ),
      );
}

class _Renew extends StatefulWidget {
  const _Renew(this.plans, this.until, this.chosen);

  /// Paket dari server: months, discount (persen), normal, dan price setelah diskon.
  final List<Map<String, dynamic>> plans;
  final DateTime until;

  /// Lama paket yang dipilih saat mendaftar, bila ada.
  final int? chosen;

  @override
  State<_Renew> createState() => _RenewState();
}

class _RenewState extends State<_Renew> {
  late Map<String, dynamic> _plan = widget.plans.firstWhere((p) => p['months'] == widget.chosen, orElse: () => widget.plans.first);

  @override
  Widget build(BuildContext context) => _SheetBody('Perpanjang langganan', [
        Text(widget.until.isAfter(DateTime.now()) ? 'Masa aktif ditambahkan setelah ${longDate(widget.until)}.' : 'Masa aktif dihitung sejak pembayaran diterima.', style: _grey),
        const SizedBox(height: 12),
        for (final p in widget.plans)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              selected: p == _plan,
              child: _Box(
                border: p == _plan ? C.teal : C.line,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                onTap: () => setState(() => _plan = p),
                child: Row(children: [
                  Icon(p == _plan ? Icons.radio_button_checked : Icons.radio_button_off, size: 20, color: p == _plan ? C.teal : C.sub),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${p['months']} bulan', style: _head),
                      if (p['discount'] != 0) Text('Hemat ${p['discount']}%', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.teal)),
                    ]),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(rp(p['price'] as int), style: _head),
                    if (p['discount'] != 0) Text(rp(p['normal'] as int), semanticsLabel: 'Harga normal ${rp(p['normal'] as int)}', style: _grey.copyWith(decoration: TextDecoration.lineThrough)),
                  ]),
                ]),
              ),
            ),
          ),
        const SizedBox(height: 8),
        GradientButton('Buat tagihan', onPressed: () => Navigator.pop(context, _plan)),
      ]);
}

/// Cara membayar lewat transfer; dikonfirmasi admin setelah uang masuk.
class _Transfer extends StatelessWidget {
  const _Transfer(this.invoice, this.bank);

  final _Invoice invoice;
  final String bank;

  Widget _copy(BuildContext context, String label, String shown, String copied) => Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: const TextStyle(fontSize: 12.5, color: C.sub)), Text(shown, style: _head)])),
        IconButton(onPressed: () => Clipboard.setData(ClipboardData(text: copied)), tooltip: 'Salin $label', icon: const Icon(Icons.copy_outlined, size: 19, color: C.teal)),
      ]);

  @override
  Widget build(BuildContext context) => _SheetBody('Bayar tagihan', [
        _copy(context, 'Jumlah', rp(invoice.amount), '${invoice.amount}'),
        const Divider(height: 18, color: C.line),
        _copy(context, 'Transfer ke', bank, bank),
        const Divider(height: 18, color: C.line),
        _copy(context, 'Nomor invoice', invoice.code, invoice.code),
        const SizedBox(height: 12),
        const Text('1. Transfer sesuai jumlah di atas dan cantumkan nomor invoice di berita transfer.\n2. Kirim bukti lewat WhatsApp. Lengkapi tanggal dan nama pengirim, lalu lampirkan fotonya.\n3. Tagihan menjadi Lunas setelah pembayaran kami periksa.', style: _grey),
        const SizedBox(height: 16),
        GradientButton('Kirim bukti lewat WhatsApp', onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);
          if (!await openLink(invoice.confirmUrl)) {
            messenger.showSnackBar(const SnackBar(content: Text('WhatsApp tidak bisa dibuka.')));
          }
        }),
      ]);
}

class _Proof extends StatelessWidget {
  const _Proof(this.invoice, this.shop);

  final _Invoice invoice;
  final String shop;

  @override
  Widget build(BuildContext context) {
    final paid = invoice.date('paid_at');
    return _SheetBody('Bukti Pembayaran', [
      const Icon(Icons.check_circle, size: 44, color: formGreen),
      const SizedBox(height: 6),
      Text(rp(invoice.amount), textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: C.ink)),
      const Text('Lunas', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: formGreen)),
      const SizedBox(height: 14),
      const Divider(height: 1, color: C.line),
      const SizedBox(height: 8),
      _Row('Nomor invoice', invoice.code),
      _Row('Toko', shop),
      _Row('Keterangan', '${invoice.title}, ${invoice.detail}'),
      if (invoice.period != null) _Row('Periode layanan', invoice.period!),
      _Row('Cara bayar', invoice.method),
      if (paid != null) _Row('Tanggal lunas', '${longDate(paid)}, ${clock(paid)}'),
      const SizedBox(height: 16),
      OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup')),
    ]);
  }
}
