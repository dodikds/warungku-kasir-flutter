import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warungku_kasir/models.dart';
import 'package:warungku_kasir/providers.dart';
import 'package:warungku_kasir/screens/home.dart';
import 'package:warungku_kasir/screens/product_form.dart';

import 'dashboard_test.dart' show pumpHome;
import 'fakes.dart';

class _Db extends FakeDb {
  final added = <Product>[];

  @override
  Future<void> putProduct(Product item) async => added.add(item);
  @override
  Future<List<Product>> products([String query = '', bool lowestStockFirst = false]) async => [...await super.products(), ...added];
}

class _Server extends FakeServer {
  _Server() : super(serverOverview());

  bool skuTaken = false;
  bool offline = false;
  final posts = <Map<String, dynamic>>[];
  final categories = [{'id': 3, 'name': 'Makanan'}];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? a, Future<void>? b) async {
    ResponseBody json(Object body, int status) => ResponseBody.fromString(jsonEncode(body), status, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
    if (o.path == 'categories') {
      if (o.method == 'GET') return json(categories, 200);
      categories.add({'id': 4, 'name': (o.data as Map)['name'] as String});
      return json(categories.last, 201);
    }
    if (o.path == 'products' && o.method == 'POST') {
      if (offline) throw DioException.connectionError(requestOptions: o, reason: 'mati');
      if (skuTaken) return json({'errors': {'sku': ['SKU sudah dipakai.']}}, 422);
      final form = Map<String, dynamic>.from(o.data as Map);
      posts.add(form);
      return json({'id': 77, ...form}, 201);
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

final _button = find.widgetWithText(FloatingActionButton, 'Tambah Produk');

Future<_Server> _open(WidgetTester tester, {double width = 360, double scale = 1, String role = 'owner'}) async {
  final server = _Server();
  await pumpHome(tester, server, db: _Db(), width: width, scale: scale);
  if (role != 'owner') {
    final auth = ProviderScope.containerOf(tester.element(find.byType(HomeScreen))).read(authProvider.notifier);
    auth.state = AsyncData(Profile({'id': 1, 'name': 'Budi', 'role': role}, auth.state.value!.tenant));
  }
  await tester.tap(find.text('Produk').last);
  await tester.pumpAndSettle();
  return server;
}

void main() {
  setUpAll(() async {
    await (FontLoader('Figtree')..addFont(rootBundle.load('assets/fonts/Figtree.ttf'))).load();
  });

  testWidgets('tombol di atas navigasi, produk tersimpan dan tampil di daftar', (tester) async {
    final server = await _open(tester);
    expect(tester.getBottomLeft(_button).dy, lessThan(tester.getTopLeft(find.byIcon(Icons.home_outlined).last).dy));
    await tester.tap(_button);
    await tester.pumpAndSettle();
    for (final (k, v) in [('name', 'Teh Botol'), ('sell_price', '5000'), ('buy_price', '3500'), ('stock', '1200'), ('min_stock', '10'), ('sku', 'TB1')]) {
      await tester.enterText(find.byKey(ValueKey(k)), v);
    }
    await tester.pumpAndSettle();
    expect(find.text('5.000'), findsOneWidget);
    expect(find.text('Untung Rp1.500 per barang.'), findsOneWidget);
    await _tap(tester, find.text('+ Kategori baru'));
    await tester.enterText(find.byType(TextField).last, 'Minuman');
    await _tap(tester, find.text('Tambah'));
    expect(find.text('Minuman'), findsOneWidget);
    await _tap(tester, find.text('Simpan Produk'));

    expect(server.posts.single, {'name': 'Teh Botol', 'category_id': 4, 'sku': 'TB1', 'barcode': null, 'sell_price': 5000, 'buy_price': 3500, 'stock': 1200, 'min_stock': 10});
    expect(find.byType(ProductFormScreen), findsNothing);
    expect(find.text('Teh Botol ditambahkan.'), findsOneWidget);
    expect(find.text('Teh Botol'), findsOneWidget);
  });

  testWidgets('isian salah, SKU terpakai, tanpa internet, dan batal', (tester) async {
    final server = await _open(tester);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Simpan Produk'));
    expect(find.text('Isi nama produk.'), findsOneWidget);
    expect(find.text('Isi harga jual.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('name')), 'Teh');
    await tester.enterText(find.byKey(const ValueKey('sell_price')), '5000');
    server.skuTaken = true;
    await _tap(tester, find.text('Simpan Produk'));
    expect(find.text('SKU sudah dipakai.'), findsOneWidget);
    server.offline = true;
    await _tap(tester, find.text('Simpan Produk'));
    expect(find.text('Tidak bisa terhubung ke server.'), findsOneWidget);
    expect(find.text('Teh'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Buang'));
    expect(find.byType(ProductFormScreen), findsNothing);
  });

  testWidgets('kasir tidak melihat tombol', (tester) async {
    await _open(tester, role: 'cashier');
    expect(find.text('Semua produk'), findsOneWidget);
    expect(_button, findsNothing);
  });

  testWidgets('cari produk dengan keyboard terbuka tidak meluap', (tester) async {
    await _open(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final (width, scale) in [(320.0, 1.0), (360.0, 1.4), (800.0, 1.0)]) {
    testWidgets('formulir muat di lebar $width skala $scale', (tester) async {
      await _open(tester, width: width, scale: scale);
      await tester.tap(_button);
      await tester.pumpAndSettle();
      expect(find.byType(ProductFormScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
