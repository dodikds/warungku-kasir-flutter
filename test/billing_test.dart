import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warungku_kasir/models.dart';
import 'package:warungku_kasir/providers.dart';
import 'package:warungku_kasir/screens/billing.dart';
import 'package:warungku_kasir/screens/home.dart';
import 'package:warungku_kasir/screens/users.dart';
import 'package:warungku_kasir/widgets/side_menu.dart';

import 'dashboard_test.dart' show pumpHome;
import 'fakes.dart';

Map<String, dynamic> _invoice(int id, String status, int months, {String method = 'manual', List<Object>? users}) => {
      'id': id, 'code': 'INV-261228-KODE$id', 'months': months, 'amount': months * 20000, 'status': status, 'method': method, 'payment_url': null, //
      'created_at': '2026-12-26T05:00:00Z', 'paid_at': status == 'paid' ? '2026-12-26T05:00:00Z' : null, 'due_at': '2027-01-14T05:00:00Z',
      'period_start': '2027-01-14T05:00:00Z', 'period_end': '2027-02-14T05:00:00Z', 'users': users,
    };

class _Server extends FakeServer {
  _Server() : super(serverOverview());

  bool offline = false;

  /// Paket yang dipilih saat mendaftar.
  int? planMonths;

  /// Jawaban tombol bayar: null berarti transfer manual.
  String? payUrl;
  String payStatus = 'pending';
  final sent = <(String, String, Object?)>[];
  final invoices = [
    _invoice(3, 'pending', 1, users: [{'name': 'Budi', 'role': 'owner'}, {'name': 'Sari', 'role': 'cashier'}]),
    _invoice(2, 'paid', 3),
    _invoice(1, 'paid', 0, method: 'trial', users: [{'name': 'Budi', 'role': 'owner'}]),
  ];
  final users = <Map<String, dynamic>>[
    {'id': 1, 'name': 'Budi', 'email': 'budi@toko.id', 'role': 'owner', 'is_active': true},
    {'id': 2, 'name': 'Sari', 'email': 'sari@toko.id', 'role': 'cashier', 'is_active': true},
  ];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? a, Future<void>? b) async {
    ResponseBody json(Object body) => ResponseBody.fromString(jsonEncode(body), 200, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
    if (o.method != 'GET') sent.add((o.method, o.path, o.data));
    if (o.path == 'billing') {
      if (offline) throw DioException.connectionError(requestOptions: o, reason: 'mati');
      if (o.method == 'POST') {
        final m = (o.data as Map)['months'] as int;
        invoices.insert(0, {..._invoice(4, 'pending', m), 'amount': m == 6 ? 108000 : m * 20000});
        return json(invoices.first);
      }
      return json({
        'tenant': {'id': 1, 'name': 'Toko Budi', 'active_until': '2099-01-14T05:00:00Z', 'is_trial': false, 'plan_months': planMonths},
        'active_users': 2, 'price_monthly': 20000,
        'plans': [for (final (m, d) in [(1, 0), (3, 5), (6, 10), (12, 15)]) {'months': m, 'discount': d, 'normal': m * 20000, 'price': m * 200 * (100 - d)}],
        'bank_info': 'BNI 123 a.n. Budi', 'invoices': invoices, //
      });
    }
    if (o.path.endsWith('/pay')) return json({...invoices.firstWhere((i) => o.path == 'billing/${i['id']}/pay'), 'payment_url': payUrl, 'status': payStatus, 'confirm_url': 'https://wa.me/62800?text=KONFIRMASI%20%26%20INV'});
    if (o.path == 'users' && o.method == 'POST') users.add({'id': 3, 'is_active': true, ...o.data as Map});
    if (o.path == 'users/2') users[1] = {...users[1], ...o.data as Map};
    if (o.path.startsWith('users')) return json(o.method == 'GET' ? users : <String, Object>{});
    return super.fetch(o, a, b);
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _show(WidgetTester tester, Finder f) => tester.scrollUntilVisible(f, 150, scrollable: find.descendant(of: find.byType(BillingScreen), matching: find.byType(Scrollable)).first);

Future<_Server> _open(WidgetTester tester, {String role = 'owner', String menu = 'Tagihan dan Langganan', double width = 360, double scale = 1, bool offline = false, int? planMonths}) async {
  final server = _Server()
    ..offline = offline
    ..planMonths = planMonths;
  await pumpHome(tester, server, width: width, scale: scale);
  if (role != 'owner') {
    final auth = ProviderScope.containerOf(tester.element(find.byType(HomeScreen))).read(authProvider.notifier);
    auth.state = AsyncData(Profile({'id': 1, 'name': 'Budi', 'role': role}, auth.state.value!.tenant));
  }
  await _tap(tester, find.byTooltip('Menu'));
  final side = find.byType(SideMenu);
  await tester.enterText(find.descendant(of: side, matching: find.byType(TextField)), menu);
  await tester.pumpAndSettle();
  await _tap(tester, find.descendant(of: side, matching: find.text(menu)).last);
  return server;
}

void main() {
  setUpAll(() async {
    await (FontLoader('Figtree')..addFont(rootBundle.load('assets/fonts/Figtree.ttf'))).load();
  });

  testWidgets('ringkasan, rincian pengguna, dan pembayaran transfer', (tester) async {
    await _open(tester);
    expect(find.text('Tagihan Sistem'), findsOneWidget);
    expect(find.text('1 tagihan menunggu pembayaran'), findsOneWidget);
    expect(find.text('14 Jan 2099'), findsOneWidget);
    expect(ProviderScope.containerOf(tester.element(find.byType(BillingScreen))).read(authProvider).value!.shopName, 'Toko Budi');
    await _show(tester, find.text('Rincian 2 pengguna'));
    expect(find.text('14 Jan 2027 sampai 14 Feb 2027'), findsOneWidget);
    await _tap(tester, find.text('Rincian 2 pengguna'));
    expect(find.text('Sari'), findsOneWidget);
    await _tap(tester, find.text('Bayar sekarang'));
    expect(find.text('BNI 123 a.n. Budi'), findsOneWidget);
    expect(find.text('Kirim bukti lewat WhatsApp'), findsOneWidget);
  });

  testWidgets('kirim bukti memakai format dari server', (tester) async {
    final opened = <String>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      opened.add((call.arguments as Map)['url'] as String);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await _open(tester);
    await _show(tester, find.text('Bayar sekarang'));
    await _tap(tester, find.text('Bayar sekarang'));
    await _tap(tester, find.text('Kirim bukti lewat WhatsApp'));
    expect(opened, ['https://wa.me/62800?text=KONFIRMASI%20%26%20INV']);
  });

  testWidgets('bayar membuka halaman Midtrans', (tester) async {
    final opened = <String>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      opened.add((call.arguments as Map)['url'] as String);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final server = await _open(tester)..payUrl = 'https://app.sandbox.midtrans.com/snap/v4/redirection/x';
    await _show(tester, find.text('Bayar sekarang'));
    await _tap(tester, find.text('Bayar sekarang'));
    expect(opened, [server.payUrl]);
    expect(find.text('Bayar tagihan'), findsNothing);
    server.payStatus = 'paid';
    await _tap(tester, find.text('Bayar sekarang'));
    expect(find.text('Tagihan ini sudah lunas.'), findsOneWidget);
    expect(opened, hasLength(1));
  });

  testWidgets('cari dan bukti bayar', (tester) async {
    await _open(tester);
    await _show(tester, find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'awal');
    await tester.pumpAndSettle();
    await _show(tester, find.text('Lihat bukti bayar'));
    expect(find.text('INV-261228-KODE3'), findsNothing);
    expect(find.text('Langganan awal'), findsOneWidget);
    await _tap(tester, find.text('Lihat bukti bayar'));
    expect(find.text('Bukti Pembayaran'), findsOneWidget);
    expect(find.text('Masa coba gratis'), findsOneWidget);
    await _tap(tester, find.text('Tutup'));
    for (final (q, hit) in [('60.000', true), ('60000', true), ('tidak ada', false)]) {
      await tester.enterText(find.byType(TextField), q);
      await tester.pumpAndSettle();
      expect(find.text('INV-261228-KODE2', skipOffstage: false), hit ? findsOneWidget : findsNothing, reason: q);
    }
    expect(find.text('Tagihan tidak ditemukan.'), findsOneWidget);
  });

  testWidgets('perpanjang membuat tagihan, yang sama tidak ditumpuk', (tester) async {
    final server = await _open(tester);
    await _tap(tester, find.text('Perpanjang langganan'));
    await _tap(tester, find.text('Buat tagihan'));
    expect(server.sent.single.$2, 'billing/3/pay');
    expect(find.text('INV-261228-KODE3'), findsWidgets);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Perpanjang langganan'));
    for (final t in ['Hemat 5%', 'Hemat 10%', 'Hemat 15%', 'Rp57.000', 'Rp108.000', 'Rp204.000', 'Rp240.000']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    await _tap(tester, find.text('6 bulan'));
    await _tap(tester, find.text('Buat tagihan'));
    expect(server.sent.last.$3, {'months': 6});
    expect(find.text('Bayar tagihan'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('2 tagihan menunggu pembayaran', skipOffstage: false), findsOneWidget);
    expect(find.text('Rp128.000', skipOffstage: false), findsOneWidget);
  });

  testWidgets('paket dari pendaftaran langsung terpilih', (tester) async {
    for (final (chosen, sent) in [(12, 12), (5, 1)]) {
      final server = await _open(tester, planMonths: chosen);
      server.invoices.removeWhere((i) => i['status'] == 'pending');
      await tester.fling(find.byType(Scrollable).last, const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Perpanjang langganan'));
      await _tap(tester, find.text('Buat tagihan'));
      expect(server.sent.firstWhere((s) => s.$2 == 'billing').$3, {'months': sent});
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });

  testWidgets('pilihan paket muat di layar sempit dengan huruf besar', (tester) async {
    await _open(tester, width: 320, scale: 1.6);
    await _show(tester, find.text('Perpanjang langganan'));
    await _tap(tester, find.text('Perpanjang langganan'));
    await tester.ensureVisible(find.text('Buat tagihan'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('menu bawah berpindah halaman', (tester) async {
    await _open(tester);
    expect(find.text('Toko Online'), findsNothing);
    await tester.tap(find.text('Produk').last);
    await tester.pumpAndSettle();
    expect(find.byType(BillingScreen), findsNothing);
    expect(find.text('Kopi Susu'), findsOneWidget);
  });

  testWidgets('kelola pengguna: tambah dan nonaktifkan', (tester) async {
    final server = await _open(tester);
    await _tap(tester, find.text('Kelola pengguna'));
    expect(find.byType(UsersScreen), findsOneWidget);
    await _tap(tester, find.text('Tambah Pengguna'));
    await _tap(tester, find.text('Simpan'));
    expect(find.text('Isi nama pengguna.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('nama')), 'Tono');
    await tester.enterText(find.byKey(const ValueKey('email')), 'tono@toko.id');
    await tester.enterText(find.byKey(const ValueKey('sandi')), 'rahasia123');
    await _tap(tester, find.text('Admin'));
    await _tap(tester, find.text('Simpan'));
    expect(server.sent.last, isA<(String, String, Object?)>().having((s) => s.$3, 'isi', {'name': 'Tono', 'email': 'tono@toko.id', 'password': 'rahasia123', 'role': 'admin'}));
    expect(find.text('Tono'), findsOneWidget);
    await _tap(tester, find.text('Sari'));
    await _tap(tester, find.text('Bisa masuk'));
    await _tap(tester, find.text('Simpan'));
    expect(server.sent.last.$2, 'users/2');
    expect(server.sent.last.$3, {'name': 'Sari', 'role': 'cashier', 'is_active': false});
    expect(find.text('Kasir · Nonaktif'), findsOneWidget);
    // Pemilik tidak bisa diubah dari sini.
    await _tap(tester, find.text('Budi'));
    expect(find.text('Ubah Pengguna'), findsNothing);
  });

  testWidgets('kasir ditolak', (tester) async {
    await _open(tester, role: 'cashier');
    expect(find.byType(BillingScreen), findsNothing);
    expect(find.text('Hanya pemilik yang bisa membuka Tagihan dan Langganan.'), findsOneWidget);
  });

  testWidgets('server mati lalu coba lagi', (tester) async {
    final server = await _open(tester, offline: true);
    expect(find.text('Tidak bisa terhubung ke server.'), findsOneWidget);
    server.offline = false;
    await _tap(tester, find.text('Coba lagi'));
    expect(find.text('Belum dibayar'), findsOneWidget);
  });

  for (final (width, scale) in [(320.0, 1.0), (360.0, 1.4), (800.0, 1.0)]) {
    testWidgets('tagihan muat di lebar $width skala $scale', (tester) async {
      await _open(tester, width: width, scale: scale);
      await _show(tester, find.text('INV-261228-KODE1'));
      expect(tester.takeException(), isNull);
    });
  }
}
