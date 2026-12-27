import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warungku_kasir/core/theme.dart';
import 'package:warungku_kasir/screens/home.dart';

import 'fakes.dart';

Future<void> pumpHome(WidgetTester tester, FakeServer server, {FakeDb? db, double width = 360, double scale = 1}) async {
  FlutterSecureStorage.setMockInitialValues({});
  tester.view
    ..physicalSize = Size(width * 2, 1600)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  tester.binding.defaultBinaryMessenger.setMockStreamHandler(
    const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
    MockStreamHandler.inline(onListen: (_, __) {}),
  );
  await tester.pumpWidget(ProviderScope(
    overrides: fakeOverrides(server, db: db),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      locale: const Locale('id'),
      supportedLocales: const [Locale('id')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
      home: const HomeScreen(),
    ),
  ));
  await tester.pumpAndSettle();
}

final _scroll = find.byType(Scrollable).first;

Future<void> _show(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Figtree')..addFont(rootBundle.load('assets/fonts/Figtree.ttf'));
    await loader.load();
  });

  testWidgets('menampilkan angka server dan perbandingannya', (tester) async {
    final server = FakeServer(serverOverview());
    await pumpHome(tester, server);
    expect(server.requests.last.queryParameters, {'from': '2026-12-26', 'to': '2026-12-26'});
    expect(find.text('Penjualan hari ini, sampai 13.01'), findsOneWidget);
    expect(find.text('Rp1.250.000'), findsWidgets);
    expect(find.text('naik Rp150.000 (14%) dari kemarin di jam yang sama'), findsOneWidget);
    expect(find.text('Sabtu lalu belum ada penjualan di jam yang sama'), findsOneWidget);
    expect(find.text('3 produk stoknya menipis'), findsOneWidget);
    expect(find.text('28'), findsOneWidget);

    await tester.tap(find.text('7 Hari'));
    await tester.pumpAndSettle();
    expect(server.requests.last.queryParameters, {'from': '2026-12-20', 'to': '2026-12-26'});
  });

  testWidgets('laba disembunyikan sampai ikon mata diketuk', (tester) async {
    await pumpHome(tester, FakeServer(serverOverview()));
    expect(find.text('Rp••••'), findsNWidgets(2));
    expect(find.text('Rp416.666'), findsNothing);
    final eye = find.bySemanticsLabel('Tampilkan Potensi keuntungan');
    await _show(tester, eye);
    await tester.tap(eye);
    await tester.pumpAndSettle();
    expect(find.text('Rp416.666'), findsOneWidget);
  });

  testWidgets('tanpa internet memakai transaksi di perangkat dan tidak mengklaim beres', (tester) async {
    await pumpHome(tester, FakeServer(null), db: FakeDb([saleRow(DateTime(2026, 12, 26, 9), [(1, 'Kopi', 2, 12000)])]));
    expect(find.textContaining('Menampilkan transaksi dari perangkat ini saja'), findsOneWidget);
    expect(find.text('Rp24.000'), findsWidgets);
    expect(find.textContaining('Semua beres'), findsNothing);
    expect(find.text('Cek stok'), findsNothing);
  });

  testWidgets('tabel, pencarian menu, mode ringkas, dan pintasan', (tester) async {
    await pumpHome(tester, FakeServer(serverOverview(empty: true)));
    expect(find.textContaining('Semua beres', findRichText: true), findsOneWidget);

    await _show(tester, find.text('Lihat tabel'));
    await tester.tap(find.text('Lihat tabel'));
    await tester.pumpAndSettle();
    expect(find.text('sampai 09.00'), findsOneWidget);

    await _show(tester, find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'printer');
    await tester.pumpAndSettle();
    expect(find.text('Struk'), findsOneWidget);
    expect(find.text('Bagi Hasil'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ganti'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Warung (Ringkas)'));
    await tester.pumpAndSettle();
    expect(find.text('Bagi Hasil'), findsNothing);

    await _show(tester, find.text('Atur'));
    expect(tester.getTopRight(find.text('Atur')).dx, closeTo(360 - 16 - 18, 2)); // rata kanan
    await tester.tap(find.text('Atur'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih 3 pintasan (3/3)'), findsOneWidget);
  });

  testWidgets('navigasi bawah dan tombol kembali', (tester) async {
    await pumpHome(tester, FakeServer(serverOverview()));
    await tester.tap(find.text('Cari').last);
    await tester.pumpAndSettle();
    expect(find.text('Kopi Susu'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Outlet aktif'), findsOneWidget);
    await tester.tap(find.text('Kasir').last);
    await tester.pumpAndSettle();
    expect(find.text('Keranjang kosong'), findsOneWidget);
  });

  // Overflow otomatis menggagalkan uji.
  for (final (width, scale) in [(320.0, 1.0), (360.0, 1.4), (800.0, 1.0)]) {
    testWidgets('muat di lebar $width dengan skala huruf $scale', (tester) async {
      await pumpHome(tester, FakeServer(serverOverview()), width: width, scale: scale);
      await tester.drag(_scroll, const Offset(0, -6000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
