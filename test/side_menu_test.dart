import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warungku_kasir/providers.dart';
import 'package:warungku_kasir/screens/home.dart';
import 'package:warungku_kasir/widgets/side_menu.dart';

import 'dashboard_test.dart' show pumpHome;
import 'fakes.dart';

final _menu = find.byType(SideMenu);
Finder _in(Finder f) => find.descendant(of: _menu, matching: f);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _openMenu(WidgetTester tester, {double width = 360, double scale = 1}) async {
  await pumpHome(tester, FakeServer(serverOverview()), width: width, scale: scale);
  await _tap(tester, find.byTooltip('Menu'));
  expect(_menu, findsOneWidget);
}

void main() {
  setUpAll(() async {
    await (FontLoader('Figtree')..addFont(rootBundle.load('assets/fonts/Figtree.ttf'))).load();
  });

  testWidgets('isi menu, tombol tutup, dan pindah halaman', (tester) async {
    await _openMenu(tester);
    for (final t in ['PINNED MENU', 'Pelanggan', 'QRIS', 'MENU UTAMA', 'Beranda', 'Produk', 'Kasir', 'Penjualan', 'Laporan', 'Pemilik', 'Budi']) {
      expect(_in(find.text(t)), findsOneWidget, reason: t);
    }
    await _tap(tester, find.byTooltip('Tutup menu'));
    expect(_menu, findsNothing);

    await _tap(tester, find.byTooltip('Menu'));
    await _tap(tester, _in(find.text('Produk')));
    expect(_menu, findsNothing);
    expect(find.text('Kopi Susu'), findsOneWidget);

    // Tombol kembali menutup menu dulu, baru pindah tab.
    tester.state<ScaffoldState>(find.descendant(of: find.byType(HomeScreen), matching: find.byType(Scaffold)).first).openDrawer();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_menu, findsNothing);
    expect(find.text('Kopi Susu'), findsOneWidget);
  });

  testWidgets('menu yang belum ada di aplikasi memberi tahu pengguna', (tester) async {
    await _openMenu(tester);
    await _tap(tester, _in(find.text('Laporan')));
    expect(find.text('Laporan dikelola lewat website.'), findsOneWidget);
  });

  testWidgets('pencarian, kategori, dan sematan', (tester) async {
    await _openMenu(tester);
    await tester.enterText(_in(find.byType(TextField)), 'printer');
    await tester.pumpAndSettle();
    expect(_in(find.text('Struk')), findsOneWidget);
    expect(_in(find.text('Beranda')), findsNothing);
    await tester.enterText(_in(find.byType(TextField)), '');
    await tester.pumpAndSettle();

    await _tap(tester, find.byTooltip('Lepas sematan QRIS'));
    expect(_in(find.text('QRIS')), findsNothing);
    await _tap(tester, _in(find.text('JUALAN')));
    await _tap(tester, find.byTooltip('Sematkan Sales'));
    expect(ProviderScope.containerOf(tester.element(_menu)).read(homePrefsProvider).value!.pinned, ['pelanggan', 'sales']);
  });

  testWidgets('keluar meminta konfirmasi', (tester) async {
    await _openMenu(tester);
    final container = ProviderScope.containerOf(tester.element(_menu));
    await _tap(tester, find.byTooltip('Keluar'));
    await _tap(tester, find.text('Batal'));
    expect(container.read(authProvider).value, isNotNull);
    await _tap(tester, find.byTooltip('Keluar'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Keluar'));
    expect(container.read(authProvider).value, isNull);
  });

  for (final (width, scale) in [(320.0, 1.0), (360.0, 1.4), (800.0, 1.0)]) {
    testWidgets('menu muat di lebar $width dengan skala huruf $scale', (tester) async {
      await _openMenu(tester, width: width, scale: scale);
      expect(tester.takeException(), isNull);
    });
  }
}
