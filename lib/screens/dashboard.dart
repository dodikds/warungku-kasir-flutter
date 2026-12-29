import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/dates.dart';
import '../core/menu.dart';
import '../core/money.dart';
import '../core/theme.dart';
import '../providers.dart';
import '../services/overview.dart';
import '../widgets/charts.dart';
import '../widgets/menu.dart';
import '../widgets/outlet.dart';

const _muted = Color(0xD9FFFFFF);
const _h2 = TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink);
const _body = TextStyle(fontSize: 13, height: 1.45, fontWeight: FontWeight.w500, color: C.sub);
const _link = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.teal, decoration: TextDecoration.underline, decorationColor: C.teal);

/// Sebutan periode untuk judul & perbandingan.
extension on Overview {
  String get name => switch (period.kind) {
        PeriodKind.today => 'hari ini',
        PeriodKind.week => '7 hari terakhir',
        PeriodKind.month => 'bulan ini',
        PeriodKind.custom => rangeText(from, to),
      };
  String get versus => isToday ? 'kemarin' : (singleDay ? 'hari sebelumnya' : 'periode sebelumnya');
}

String _capital(String s) => s[0].toUpperCase() + s.substring(1);

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key, required this.onOpen, required this.onMenu, required this.onRefresh});

  final void Function(MenuEntry) onOpen;
  final VoidCallback onMenu;
  final Future<void> Function() onRefresh;

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardState();
}

class _DashboardState extends ConsumerState<DashboardScreen> {
  final _menuKey = GlobalKey();
  String _menuQuery = '';
  bool _table = false;
  bool _showProfit = false;
  bool _showUnpaid = false;

  void _go(String id) => widget.onOpen(menus.firstWhere((m) => m.id == id));

  Future<void> _pickDates() async {
    final now = ref.read(clockProvider)();
    final picked = await showDateRangePicker(context: context, firstDate: DateTime(now.year - 5), lastDate: dateOnly(now));
    if (picked == null || !mounted) return;
    if (dayCount(picked.start, picked.end) > 366) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Rentang tanggal maksimal 366 hari.')));
      return;
    }
    ref.read(periodProvider.notifier).state = Period(PeriodKind.custom, picked.start, picked.end);
  }

  void _pickMode(bool full) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (value, title, text) in const [
              (true, 'Corporate (Lengkap)', 'Semua menu ditampilkan.'),
              (false, 'Warung (Ringkas)', 'Hanya menu yang dipakai sehari-hari.'),
            ])
              ListTile(
                title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(text),
                trailing: value == full ? const Icon(Icons.check, color: C.teal) : null,
                onTap: () {
                  ref.read(homePrefsProvider.notifier).save(full: value);
                  Navigator.pop(c);
                },
              ),
          ]),
        ),
      );

  void _editShortcuts(List<String> current) {
    final chosen = [...current];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(c).height * .75,
            child: Column(children: [
              Text('Pilih 3 pintasan (${chosen.length}/3)', style: _h2),
              Expanded(
                child: ListView(children: [
                  for (final m in ref.read(menusProvider))
                    CheckboxListTile(
                      value: chosen.contains(m.id),
                      secondary: MenuIcon(m),
                      title: Text(m.label),
                      onChanged: chosen.length == 3 && !chosen.contains(m.id) ? null : (v) => update(() => v! ? chosen.add(m.id) : chosen.remove(m.id)),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: chosen.length != 3
                        ? null
                        : () {
                            ref.read(homePrefsProvider.notifier).save(shortcuts: chosen);
                            Navigator.pop(c);
                          },
                    child: const Text('Simpan'),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final who = ref.watch(authProvider).valueOrNull;
    if (who == null) return const SizedBox.shrink();
    final prefs = ref.watch(homePrefsProvider).valueOrNull ?? const HomePrefs();
    final overview = ref.watch(overviewProvider);
    final o = overview.valueOrNull;
    final busy = overview.isLoading || ref.watch(syncingProvider);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Column(children: [
        _header(who.shopName, prefs.full),
        SizedBox(height: 2, child: busy ? const LinearProgressIndicator() : null),
        Expanded(
          child: RefreshIndicator(
            onRefresh: widget.onRefresh,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.paddingOf(context).bottom + 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (!who.isActive) const _Notice('Masa aktif habis. Perpanjang lewat website untuk berjualan lagi.', Color(0xFFFEE2E2), Color(0xFF991B1B)),
                if (o?.offlineReason case final reason?) _Notice('$reason Menampilkan transaksi dari perangkat ini saja.', C.amber, C.amberInk),
                if (o != null) ...[
                  _hero(o, who.isActive),
                  _money(o, who.user['role'] == 'cashier'),
                ] else
                  _Panel(
                    child: SizedBox(
                      height: 180,
                      child: Center(
                        child: overview.hasError
                            ? Column(mainAxisSize: MainAxisSize.min, children: [
                                const Text('Ringkasan gagal dimuat.', style: _body),
                                TextButton(onPressed: () => ref.invalidate(overviewProvider), child: const Text('Coba lagi')),
                              ])
                            : const CircularProgressIndicator(),
                      ),
                    ),
                  ),
                _tasksAndMenus(o, prefs.full),
                if (o != null) _week(o),
                _shortcuts([for (final id in prefs.shortcuts) if (ref.watch(menusProvider).any((m) => m.id == id)) id]),
                if (o != null) ...[_best(o), _busyHours(o)],
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _header(String shop, bool full) {
    final kind = ref.watch(periodProvider).kind;
    Widget chip(String label, PeriodKind k, VoidCallback onTap, [IconData? icon]) {
      final on = kind == k;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Semantics(
          selected: on,
          child: Material(
            color: on ? C.teal : Colors.white,
            shape: StadiumBorder(side: BorderSide(color: on ? C.teal : C.line)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 30),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                child: Row(children: [
                  if (icon != null) ...[Icon(icon, size: 15, color: on ? Colors.white : C.sub), const SizedBox(width: 5)],
                  Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? Colors.white : C.sub)),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    void set(PeriodKind k) => ref.read(periodProvider.notifier).state = Period(k);

    return Container(
      decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: C.line))),
      child: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 6, 0),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Beranda', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink)),
                  const SizedBox(height: 2),
                  Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 7, children: [
                    const Icon(Icons.apartment, size: 18, color: C.teal),
                    Text.rich(
                      TextSpan(text: 'Mode ', children: [
                        TextSpan(text: full ? 'Corporate' : 'Warung', style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink)),
                        TextSpan(text: full ? ' (Lengkap)' : ' (Ringkas)'),
                      ]),
                      style: _body.copyWith(fontSize: 13.5),
                    ),
                    InkWell(
                      onTap: () => _pickMode(full),
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), child: Text('Ganti', style: _link.copyWith(color: C.sub, decorationColor: C.sub))),
                    ),
                  ]),
                ]),
              ),
              IconButton(onPressed: widget.onMenu, icon: const Icon(Icons.menu, color: C.tealLight, size: 26), tooltip: 'Menu'),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
            child: OutletCard(shop),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 10, 10),
            child: Row(children: [
              chip('Pilih Tanggal', PeriodKind.custom, _pickDates, Icons.calendar_today_outlined),
              chip('Hari Ini', PeriodKind.today, () => set(PeriodKind.today)),
              chip('7 Hari', PeriodKind.week, () => set(PeriodKind.week)),
              chip('Bulan Ini', PeriodKind.month, () => set(PeriodKind.month)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _hero(Overview o, bool open) {
    final sameHour = o.isToday ? ' di jam yang sama' : '';
    String versus(Stats before, String label) {
      if (before.total == 0) return '$label belum ada penjualan$sameHour';
      if (before.total == o.current.total) return 'sama dengan $label$sameHour';
      final diff = o.current.total - before.total;
      return '${diff > 0 ? 'naik' : 'turun'} ${rp(diff.abs())} (${(diff.abs() / before.total * 100).round()}%) dari $label$sameHour';
    }

    Widget cell(String label, String value, String note) => Expanded(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w500, color: _muted)),
              FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(fontSize: 17, height: 1.4, fontWeight: FontWeight.w800, color: Colors.white))),
              Text(note, style: const TextStyle(fontSize: 12.5, height: 1.35, fontWeight: FontWeight.w600, color: _muted)),
            ]),
          ),
        );
    const divider = VerticalDivider(width: 1, thickness: 1, color: Color(0x29FFFFFF));
    final data = ChartData.of(o);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(begin: Alignment(-.6, -.8), end: Alignment(1, -.3), colors: [C.tealDark, Color(0xFF00786D)]),
        boxShadow: const [BoxShadow(color: Color(0x2600544B), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Penjualan ${o.name}${o.isToday ? ', sampai ${clock(o.at)}' : ''}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: _muted)),
          // Kasir "buka" selama langganan aktif, karena hanya saat itu transaksi bisa disimpan.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(color: const Color(0x2EFFFFFF), borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.circle, size: 8, color: open ? const Color(0xFF86EFAC) : const Color(0xFFFCA5A5)),
              const SizedBox(width: 6),
              Text(open ? 'Buka' : 'Tutup', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white)),
            ]),
          ),
        ]),
        const SizedBox(height: 4),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(rp(o.current.total), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: Colors.white))),
        const SizedBox(height: 14),
        Text(versus(o.previous, o.versus), style: const TextStyle(fontSize: 13, height: 1.45, fontWeight: FontWeight.w500, color: Colors.white)),
        if (o.lastWeek case final week?) ...[
          const SizedBox(height: 9),
          Text(versus(week, '${dayName(o.from)} ${o.isToday ? 'lalu' : 'sebelumnya'}'), style: const TextStyle(fontSize: 13, height: 1.45, fontWeight: FontWeight.w500, color: Colors.white)),
        ],
        const SizedBox(height: 22),
        DecoratedBox(
          decoration: BoxDecoration(color: const Color(0x33003B35), borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                cell('Transaksi', '${o.current.count}', compareText(o.current.count, o.previous.count, o.versus, (n) => '$n')),
                divider,
                cell('Produk terjual', '${o.current.qty} pcs', 'dari ${o.current.products} jenis produk'),
              ]),
            ),
            const Divider(height: 1, thickness: 1, color: Color(0x29FFFFFF)),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                cell('Rata-rata per transaksi', rp(o.current.average), compareText(o.current.average, o.previous.average, o.versus, rp)),
                divider,
                cell('Belum dibayar', o.unpaidTotal == null ? '-' : rp(o.unpaidTotal!), switch (o.unpaidCount) { null => 'perlu internet', 0 => 'tidak ada nota', final n => '$n nota ditahan' }),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 24),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: C.tealDark, padding: const EdgeInsets.symmetric(horizontal: 6), minimumSize: const Size(0, 44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: () => _go('kasir'),
              icon: const Icon(CupertinoIcons.barcode_viewfinder, size: 18),
              label: const FittedBox(child: Text('Buka Kasir', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 6), minimumSize: const Size(0, 44), side: const BorderSide(color: Color(0x80FFFFFF), width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: () => _go('penjualan'),
              child: const FittedBox(child: Text('Lihat Penjualan', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
            ),
          ),
        ]),
        const SizedBox(height: 26),
        Row(children: [
          Expanded(
            child: Wrap(spacing: 16, children: [
              _legend(data.mainName, false),
              if (data.compareName != null) _legend(data.compareName!, true),
            ]),
          ),
          InkWell(
            onTap: () => setState(() => _table = !_table),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(_table ? 'Lihat grafik' : 'Lihat tabel', style: _link.copyWith(color: Colors.white, decorationColor: Colors.white)),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        if (_table) _chartTable(data) else SalesLineChart(data: data),
      ]),
    );
  }

  Widget _legend(String name, bool dashed) => Row(mainAxisSize: MainAxisSize.min, children: [
        if (dashed)
          for (var i = 0; i < 2; i++) Container(width: 7, height: 2, margin: const EdgeInsets.only(right: 2), color: const Color(0xFFA7D8D1))
        else
          Container(width: 16, height: 3.5, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 6),
        Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Colors.white)),
      ]);

  Widget _chartTable(ChartData d) {
    Widget row(List<String> cells, [FontWeight weight = FontWeight.w500]) => Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0x29FFFFFF)))),
          child: Row(children: [
            for (final (i, c) in cells.indexed) Expanded(child: Text(c, textAlign: i == 0 ? TextAlign.left : TextAlign.right, style: TextStyle(fontSize: 12.5, fontWeight: weight, color: Colors.white))),
          ]),
        );
    return Column(children: [
      row([d.compare == null ? 'Tanggal' : 'Jam', d.mainName, if (d.compareName != null) d.compareName!], FontWeight.w700),
      // Titik pertama grafik kumulatif selalu 0, jadi tidak perlu ditampilkan.
      for (var i = d.compare == null ? 0 : 1; i < d.main.length; i++) row([d.xLabel(d.main[i].dx), rp(d.main[i].dy), if (d.compare != null) rp(d.compare![i].dy)]),
    ]);
  }

  Widget _money(Overview o, bool cashier) {
    final missing = cashier ? 'Hanya untuk pemilik dan admin' : 'Perlu internet';
    String compare(int? now, int? before) => now == null || before == null ? missing : _capital(compareText(now, before, o.versus, rp));

    Widget cell(IconBox icon, String label, int? value, String note, {bool? shown, VoidCallback? toggle}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 8, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                icon,
                const SizedBox(width: 8),
                Expanded(child: Text(label, style: _body)),
                if (toggle != null)
                  InkResponse(
                    onTap: toggle,
                    radius: 22,
                    child: Padding(padding: const EdgeInsets.all(2), child: Icon(shown! ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19, color: C.ink, semanticLabel: '${shown ? 'Sembunyikan' : 'Tampilkan'} $label')),
                  ),
              ]),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(shown == false ? 'Rp••••' : (value == null ? '-' : rp(value)), style: const TextStyle(fontSize: 19, height: 1.4, fontWeight: FontWeight.w700, color: C.ink)),
              ),
              Text(shown == false && value != null && toggle != null && label.startsWith('Potensi') ? 'Ketuk mata untuk melihat' : note, style: _body.copyWith(fontWeight: FontWeight.w600)),
            ]),
          ),
        );
    const divider = VerticalDivider(width: 1, thickness: 1, color: C.line);

    return _Panel(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            cell(const IconBox(Icons.account_balance_wallet_outlined), 'Uang masuk', o.current.cashIn, compare(o.current.cashIn, o.previous.cashIn)),
            divider,
            cell(const IconBox(Icons.upload, ink: Color(0xFFB91C1C), from: Color(0xFFFEE2E2), to: Color(0xFFFECACA)), 'Pengeluaran', o.current.expenses, compare(o.current.expenses, o.previous.expenses)),
          ]),
        ),
        const Divider(height: 1, color: C.line),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            cell(const IconBox(Icons.trending_up), 'Potensi keuntungan', o.current.profit, compare(o.current.profit, o.previous.profit),
                shown: _showProfit, toggle: () => setState(() => _showProfit = !_showProfit)),
            divider,
            cell(const IconBox(Icons.schedule, ink: Color(0xFF92400E), from: Color(0xFFFEF3C7), to: Color(0xFFFDE68A)), 'Belum bayar', o.unpaidTotal, o.unpaidCount == null ? 'Perlu internet' : '${o.unpaidCount} nota menunggu',
                shown: _showUnpaid, toggle: () => setState(() => _showUnpaid = !_showUnpaid)),
          ]),
        ),
        const Divider(height: 1, color: C.line),
        InkWell(
          onTap: () => showExpenses(context),
          child: Padding(padding: const EdgeInsets.fromLTRB(22, 13, 16, 13), child: Text('Rincian biaya ${o.name}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.teal))),
        ),
      ]),
    );
  }

  Widget _tasksAndMenus(Overview? o, bool full) {
    final unsent = ref.watch(unsentProvider).valueOrNull;
    // Jumlah null = tidak diketahui (offline), jadi tidak diklaim beres.
    final tasks = [
      ('Antrian belum bayar', o?.unpaidCount, '${o?.unpaidCount} nota ditahan, lanjutkan lewat kasir di website', null),
      ('Transaksi terkirim', unsent, '$unsent transaksi belum terkirim ke server', 'penjualan'),
      ('Cek stok', o?.lowStock, '${o?.lowStock} produk stoknya menipis', 'stok'),
    ];
    final open = tasks.where((t) => (t.$2 ?? 0) > 0).toList();
    final done = tasks.where((t) => t.$2 == 0).toList();
    final allowed = ref.watch(menusProvider);
    final all = allowed.where((m) => full || m.basic).toList();
    // Pencarian mencakup semua menu, juga yang disembunyikan mode Ringkas.
    final shown = _menuQuery.trim().isEmpty ? all : allowed.where((m) => m.matches(_menuQuery)).toList();
    const divider = Divider(height: 1, color: C.line);

    return _Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Heading('Perlu dibereskan', count: open.length),
        const SizedBox(height: 12),
        divider,
        if (open.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text.rich(TextSpan(
              text: done.length == tasks.length ? 'Semua beres. ' : 'Belum lengkap. ',
              style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink),
              children: [TextSpan(text: done.length == tasks.length ? 'Tidak ada yang menunggu saat ini.' : 'Sebagian data perlu internet.', style: _body)],
            )),
          )
        else
          for (final t in open)
            InkWell(
              onTap: t.$4 == null ? null : () => _go(t.$4!),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(children: [
                  const Icon(Icons.error_outline, size: 18, color: Color(0xFF92400E)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t.$3, style: _body.copyWith(color: C.ink))),
                  if (t.$4 != null) const Icon(Icons.chevron_right, size: 18, color: C.sub),
                ]),
              ),
            ),
        divider,
        if (done.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('Sudah beres:', style: _body),
            for (final t in done)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: const Color(0xFFECFDF3), borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.check, size: 14, color: Color(0xFF166534)),
                  const SizedBox(width: 5),
                  Text(t.$1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF166534))),
                ]),
              ),
          ]),
          const SizedBox(height: 18),
          divider,
        ],
        SizedBox(key: _menuKey, height: 18),
        _Heading('Semua menu', count: all.length),
        const SizedBox(height: 12),
        SearchBox(hint: 'Cari menu (mis. HPP, QRIS, struk)', onChanged: (v) => setState(() => _menuQuery = v)),
        if (shown.isEmpty) const Padding(padding: EdgeInsets.only(top: 16), child: Text('Menu tidak ditemukan.', style: _body)) else MenuGrid(entries: shown, onOpen: widget.onOpen),
      ]),
    );
  }

  Widget _week(Overview o) => _Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Heading('Penjualan 7 hari', link: 'Detail', onLink: () => _go('penjualan')),
          Text(rangeText(o.week.first.date, o.week.last.date), style: _body),
          const SizedBox(height: 8),
          WeekBars(key: ValueKey(o.week.last.date), days: o.week, lastIsToday: isoDate(o.week.last.date) == isoDate(o.at)),
        ]),
      );

  Widget _shortcuts(List<String> ids) {
    Widget tile(String label, Widget icon, VoidCallback onTap) => Expanded(
          child: Material(
            color: const Color(0xFFF3F8F7),
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 100),
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  icon,
                  const SizedBox(height: 6),
                  // Kata terpanjang ("Pengeluaran") tidak boleh terpotong di layar sempit.
                  for (final word in label.split(' ')) FittedBox(fit: BoxFit.scaleDown, child: Text(word, style: const TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w600, color: C.ink))),
                ]),
              ),
            ),
          ),
        );
    return _Panel(
      child: Column(children: [
        _Heading('Pintasan', link: 'Atur', onLink: () => _editShortcuts(ids)),
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final m in ids.map((id) => menus.firstWhere((m) => m.id == id))) ...[tile(m.label, MenuIcon(m, size: 42), () => widget.onOpen(m)), const SizedBox(width: 10)],
            tile('Semua menu', const IconBox(Icons.apps, size: 42), () => Scrollable.ensureVisible(_menuKey.currentContext!, duration: const Duration(milliseconds: 350), curve: Curves.easeOut)),
          ]),
        ),
      ]),
    );
  }

  Widget _best(Overview o) => _Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Heading('Produk terlaku', link: 'Detail', onLink: () => _go('produk')),
          Text('${_capital(o.name)}, menurut jumlah terjual', style: _body),
          const SizedBox(height: 14),
          const Divider(height: 1, color: C.line),
          if (o.best.isEmpty) Padding(padding: const EdgeInsets.only(top: 16), child: Text('Belum ada produk terjual ${o.name}.', style: _body)),
          for (final (i, b) in o.best.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(children: [
                SizedBox(width: 22, child: Text('${i + 1}', style: _body)),
                Expanded(child: Text(b.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: C.ink))),
                const SizedBox(width: 8),
                Text('${b.qty} pcs · ${rp(b.total)}', style: _body),
              ]),
            ),
        ]),
      );

  Widget _busyHours(Overview o) {
    final max = o.hourly.reduce(math.max);
    final peak = o.hourly.indexOf(max);
    return _Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Heading('Jam ramai ${o.name}'),
        Text(max == 0 ? 'Belum ada penjualan ${o.name}' : 'Penjualan terbesar pukul ${two(peak)}.00 sampai ${two(peak + 1)}.00', style: _body),
        const SizedBox(height: 16),
        HourBars(hours: o.hourly),
      ]),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.count, this.link, this.onLink});

  final String text;
  final int? count;
  final String? link;
  final VoidCallback? onLink;

  @override
  Widget build(BuildContext context) => Row(children: [
        Flexible(fit: link == null ? FlexFit.loose : FlexFit.tight, child: Text(text, style: _h2)),
        if (count != null)
          Container(
            margin: const EdgeInsets.only(left: 8),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 1),
            decoration: BoxDecoration(color: C.amber, borderRadius: BorderRadius.circular(20)),
            child: Text('$count', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.amberInk)),
          ),
        if (link != null) InkWell(onTap: onLink, child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(link!, style: _link))),
      ]);
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding = const EdgeInsets.all(18)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DecoratedBox(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x1214211F), blurRadius: 12, offset: Offset(0, 4))]),
          child: Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: C.line)),
            clipBehavior: Clip.antiAlias,
            child: Padding(padding: padding, child: child),
          ),
        ),
      );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, this.fill, this.ink);

  final String text;
  final Color fill;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(12)),
        child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ink)),
      );
}

/// Rincian pembelian stok pada periode yang sedang dipilih.
void showExpenses(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => Consumer(builder: (c, ref, _) {
        final o = ref.watch(overviewProvider).valueOrNull;
        final cashier = ref.watch(authProvider).valueOrNull?.user['role'] == 'cashier';
        final list = o?.expenses;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * .7),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
              Text(o == null ? 'Rincian biaya' : 'Rincian biaya ${o.name}', style: _h2),
              const SizedBox(height: 8),
              if (list == null)
                Text(cashier ? 'Hanya pemilik dan admin yang bisa melihat pembelian.' : 'Perlu internet untuk melihat pembelian.', style: _body)
              else if (list.isEmpty)
                const Text('Belum ada pembelian stok pada periode ini.', style: _body)
              else ...[
                for (final e in list)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(e.supplier ?? 'Tanpa supplier', style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text([e.code, if (e.note != null) e.note!].join(' · ')),
                    trailing: Text(rp(e.total), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                const Divider(color: C.line),
                Text('Total pembelian ${rp(o!.current.expenses ?? 0)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.ink)),
                if (list.length == 50) const Text('Hanya 50 pembelian terbaru yang ditampilkan.', style: _body),
              ],
            ]),
          ),
        );
      }),
    );
