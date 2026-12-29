import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warungku_kasir/models.dart';
import 'package:warungku_kasir/providers.dart';
import 'package:warungku_kasir/screens/admin.dart';
import 'package:warungku_kasir/screens/home.dart';
import 'package:warungku_kasir/widgets/side_menu.dart';

import 'dashboard_test.dart' show pumpHome;
import 'fakes.dart';

class AdminServer extends FakeServer {
  AdminServer() : super(serverOverview());

  bool fail = false;
  final confirmed = <(String, Object?)>[];
  final searched = <String>[];
  final invoices = [
    for (final (id, shop, status) in [(3, 'Toko Amarta', 'pending'), (2, 'Warung Sari', 'cancelled'), (1, 'Kedai Lunas', 'paid')])
      {'id': id, 'code': 'INV-$id', 'months': 3, 'amount': 57000, 'status': status, 'created_at': '2026-12-26T05:00:00Z', 'tenant': {'id': id, 'name': shop, 'active_until': '2027-01-14T05:00:00Z'}},
  ];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? a, Future<void>? b) async {
    ResponseBody json(Object body, [int code = 200]) => ResponseBody.fromString(jsonEncode(body), code, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
    if (o.path == 'admin/invoices') {
      final q = o.queryParameters['q'] as String;
      searched.add(q);
      return json({'data': [for (final i in invoices) if ((i['tenant'] as Map)['name'].toString().contains(q)) i], 'total': q.isEmpty ? 60 : 1});
    }
    if (o.path.startsWith('admin/')) {
      confirmed.add((o.path, o.data));
      if (fail) return json({'message': 'Tagihan ini sudah diganti.'}, 409);
      invoices.firstWhere((i) => o.path == 'admin/invoices/${i['id']}/confirm')['status'] = 'paid';
      return ResponseBody.fromString('', 204);
    }
    return super.fetch(o, a, b);
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _side(Finder f) => find.descendant(of: find.byType(SideMenu), matching: f);

Future<void> _showSide(WidgetTester tester, Finder f) => tester.scrollUntilVisible(f, 100, scrollable: _side(find.byType(Scrollable)).first);

/// Buka menu samping lalu bagian TOKO.
Future<AdminServer> _openGroup(WidgetTester tester, {bool admin = true, double width = 360, double scale = 1}) async {
  final server = AdminServer();
  await pumpHome(tester, server, width: width, scale: scale);
  final auth = ProviderScope.containerOf(tester.element(find.byType(HomeScreen))).read(authProvider.notifier);
  // Admin platform tidak harus pemilik toko.
  auth.state = AsyncData(Profile({'id': 1, 'name': 'Budi', 'role': admin ? 'cashier' : 'owner', 'is_platform_admin': admin}, auth.state.value!.tenant));
  await tester.pumpAndSettle();
  await _tap(tester, find.byTooltip('Menu'));
  await _showSide(tester, _side(find.text('TOKO')));
  await _tap(tester, _side(find.text('TOKO')));
  await _showSide(tester, _side(find.text('Tagihan dan Langganan')));
  return server;
}

Future<AdminServer> _open(WidgetTester tester, {double width = 360, double scale = 1}) async {
  final server = await _openGroup(tester, width: width, scale: scale);
  await _showSide(tester, _side(find.text('Admin Platform')));
  await _tap(tester, _side(find.text('Admin Platform')));
  expect(find.byType(AdminScreen), findsOneWidget);
  return server;
}

Future<void> _show(WidgetTester tester, Finder f) => tester.scrollUntilVisible(f, 150, scrollable: find.descendant(of: find.byType(AdminScreen), matching: find.byType(Scrollable)).first);

void main() {
  setUpAll(() async {
    await (FontLoader('Figtree')..addFont(rootBundle.load('assets/fonts/Figtree.ttf'))).load();
  });

  testWidgets('menu tidak tampil untuk pemilik toko biasa', (tester) async {
    await _openGroup(tester, admin: false);
    expect(_side(find.text('Tagihan dan Langganan')), findsOneWidget);
    expect(_side(find.text('Admin Platform')), findsNothing);
    // Gulir sampai akhir, supaya menu yang belum dibangun pun terperiksa.
    await _showSide(tester, _side(find.text('Pengaturan')));
    expect(_side(find.text('Admin Platform')), findsNothing);
    await tester.drag(_side(find.byType(ListView)), const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tester.enterText(_side(find.byType(TextField)), 'konfirmasi');
    await tester.pumpAndSettle();
    expect(_side(find.text('Menu tidak ditemukan.')), findsOneWidget);
  });

  testWidgets('konfirmasi lunas setelah penegasan', (tester) async {
    final server = await _open(tester);
    expect(find.text('Rp57.000'), findsWidgets);
    await _tap(tester, find.text('Konfirmasi lunas'));
    expect(find.textContaining('Rp57.000 dari Toko Amarta (INV-3)'), findsOneWidget);
    await _tap(tester, find.text('Batal'));
    expect(server.confirmed, isEmpty);

    await _tap(tester, find.text('Konfirmasi lunas'));
    await _tap(tester, find.text('Sudah masuk'));
    expect(server.confirmed.single.$1, 'admin/invoices/3/confirm');
    expect(server.confirmed.single.$2, {'replaced': false});
    expect(find.text('Langganan Toko Amarta diperpanjang.'), findsOneWidget);
    expect(find.text('Konfirmasi lunas'), findsNothing);
  });

  testWidgets('tagihan yang diganti diberi peringatan, kegagalan ditampilkan', (tester) async {
    final server = await _open(tester)..fail = true;
    await _show(tester, find.text('Tetap konfirmasi'));
    await _tap(tester, find.text('Tetap konfirmasi'));
    expect(find.textContaining('PERHATIAN'), findsOneWidget);
    await _tap(tester, find.text('Sudah masuk'));
    expect(server.confirmed.single.$2, {'replaced': true});
    expect(find.text('Tagihan ini sudah diganti.'), findsOneWidget);
    expect(server.searched.length, 2);
  });

  testWidgets('pencarian dan keterangan jumlah', (tester) async {
    final server = await _open(tester);
    await _show(tester, find.textContaining('Menampilkan 3 dari 60 tagihan'));
    await tester.drag(find.byType(ListView).last, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Sari');
    await _tap(tester, find.byTooltip('Cari'));
    expect(server.searched.last, 'Sari');
    expect(find.text('Warung Sari'), findsOneWidget);
    expect(find.text('Toko Amarta'), findsNothing);
  });

  for (final (width, scale) in [(320.0, 1.0), (360.0, 1.4), (800.0, 1.0)]) {
    testWidgets('muat di lebar $width dengan skala huruf $scale', (tester) async {
      await _open(tester, width: width, scale: scale);
      expect(tester.takeException(), isNull);
    });
  }
}
