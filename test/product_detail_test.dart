import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warungku_kasir/models.dart';
import 'package:warungku_kasir/providers.dart';
import 'package:warungku_kasir/screens/home.dart';
import 'package:warungku_kasir/screens/product_detail.dart';
import 'package:warungku_kasir/screens/product_form.dart';

import 'dashboard_test.dart' show pumpHome;
import 'fakes.dart';

class _Db extends FakeDb {
  Product item = const Product(id: 1, name: 'Kertas origami', barcode: '8991216072245', price: 3000, stock: 18);

  @override
  Future<List<Product>> products([String query = '', bool lowestStockFirst = false]) async => [item];
  @override
  Future<Product?> product(int id) async => item;
  @override
  Future<void> updateProduct(Product p) async => item = Product(id: p.id, name: p.name, sku: p.sku, barcode: p.barcode, price: p.price, stock: item.stock);
  @override
  Future<void> addStock(int id, int qty) async => item = Product(id: 1, name: item.name, barcode: item.barcode, price: item.price, stock: item.stock + qty);
}

class _Server extends FakeServer {
  _Server() : super(serverOverview());

  bool offline = false;
  final sent = <(String, Object?)>[];
  String role = 'owner';
  Map<String, dynamic> product = {
    'id': 1, 'name': 'Kertas origami', 'sku': null, 'barcode': '8991216072245', 'buy_price': 2000, 'sell_price': 3000, 'stock': 18, 'min_stock': 5, 'category_id': null, 'category': null, //
    'created_at': '2026-12-20T03:00:00Z', 'updated_at': '2026-12-27T12:09:00Z', 'sold_30_days': {'qty': 2, 'total': 6000},
  };
  final moves = [_move(2, 'sale', -2, 18), _move(1, 'initial', 20, 20)];

  static Map<String, dynamic> _move(int id, String type, int qty, int balance) =>
      {'id': id, 'type': type, 'qty': qty, 'balance': balance, 'note': type == 'sale' ? 'TRX-1' : null, 'created_at': '2026-12-27T12:09:00Z', 'user': {'name': 'Budi'}};

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? a, Future<void>? b) async {
    ResponseBody json(Object body) => ResponseBody.fromString(jsonEncode(body), 200, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
    final mine = o.path.startsWith('products/') || o.path.startsWith('stock-');
    if (mine && offline) throw DioException.connectionError(requestOptions: o, reason: 'mati');
    if (o.method != 'GET') sent.add((o.path, o.data));
    if (o.path == 'stock-movements') {
      final page = o.queryParameters['page'] as int;
      return json({'data': [moves[page - 1]], 'last_page': 2});
    }
    if (o.path == 'stock-adjustments') {
      moves.insert(0, _move(3, 'in', 10, 28));
      return json({});
    }
    if (o.path == 'categories') return json([{'id': 3, 'name': 'Alat tulis'}]);
    if (o.path == 'products/1') {
      if (o.method == 'PUT') product = {...product, ...o.data as Map};
      return json(role == 'cashier' ? ({...product}..remove('buy_price')) : {...product, 'movements': moves});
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

Future<_Server> _open(WidgetTester tester, {double width = 360, double scale = 1, String role = 'owner', bool offline = false}) async {
  final server = _Server()
    ..role = role
    ..offline = offline;
  await pumpHome(tester, server, db: _Db(), width: width, scale: scale);
  if (role != 'owner') {
    final auth = ProviderScope.containerOf(tester.element(find.byType(HomeScreen))).read(authProvider.notifier);
    auth.state = AsyncData(Profile({'id': 1, 'name': 'Budi', 'role': role}, auth.state.value!.tenant));
  }
  await tester.tap(find.text('Produk').last);
  await tester.pumpAndSettle();
  await _tap(tester, find.text('Kertas origami'));
  expect(find.text('Rincian Produk'), findsOneWidget);
  return server;
}

void main() {
  setUpAll(() async {
    await (FontLoader('Figtree')..addFont(rootBundle.load('assets/fonts/Figtree.ttf'))).load();
  });

  testWidgets('rincian, salin kode, dan lihat lengkap', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _open(tester);
    for (final t in ['Dijual', 'Rp2.000', 'Rp1.000 · 33,3%', 'Tanpa kategori', 'Tidak', '18 pcs', 'Stok terakhir', '-2']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.textContaining(', terjual'), findsOneWidget);
    expect(tester.getTopRight(find.text('18 pcs')).dx, closeTo(tester.getTopRight(find.text('Rp2.000')).dx, 1), reason: 'nilai rata kanan');
    await tester.tap(find.text('8991216072245'));
    await tester.pump(const Duration(seconds: 3));
    expect(copied, '8991216072245');

    await _tap(tester, find.text('Lihat lengkap'));
    expect(find.byType(ProductDetailScreen), findsOneWidget);
    for (final t in ['Penjualan 30 hari terakhir', '2 pcs', 'Rp6.000', 'Rp36.000', '5 pcs', 'Terakhir diubah']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Rincian Produk'), findsNothing, reason: 'kembali langsung ke daftar');
  });

  testWidgets('tambah stok memperbarui rincian', (tester) async {
    final server = await _open(tester);
    await _tap(tester, find.text('Tambah\nStok'));
    await _tap(tester, find.text('Simpan Stok'));
    expect(find.text('Isi jumlah barang yang masuk.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('jumlah')), '10');
    await tester.enterText(find.byKey(const ValueKey('catatan')), 'grosir');
    await tester.pumpAndSettle();
    expect(find.text('Stok 18 menjadi 28 pcs.'), findsOneWidget);
    await _tap(tester, find.text('Simpan Stok'));
    expect(server.sent.last.$2, {'mode': 'in', 'note': 'grosir', 'items': [{'product_id': 1, 'qty': 10}]});
    expect(find.text('28 pcs'), findsOneWidget);
    expect(find.text('+10'), findsOneWidget);
  });

  testWidgets('riwayat stok bertahap', (tester) async {
    await _open(tester);
    await _tap(tester, find.text('Riwayat\nStok'));
    expect(find.text('Terjual'), findsOneWidget);
    expect(find.textContaining('Budi · TRX-1'), findsOneWidget);
    expect(find.text('Stok awal'), findsNothing);
    await _tap(tester, find.text('Muat lebih banyak'));
    expect(find.text('Stok awal'), findsOneWidget);
    expect(find.text('Muat lebih banyak'), findsNothing);
  });

  testWidgets('ubah produk', (tester) async {
    final server = await _open(tester);
    await _tap(tester, find.text('Ubah\nProduk'));
    expect(find.text('3.000'), findsOneWidget);
    expect(find.byKey(const ValueKey('stock')), findsNothing);
    // Tanpa perubahan bisa langsung kembali.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ProductFormScreen), findsNothing);
    await _tap(tester, find.text('Ubah\nProduk'));
    await tester.enterText(find.byKey(const ValueKey('sell_price')), '3500');
    await _tap(tester, find.text('Simpan Perubahan'));
    expect(server.sent.last.$1, 'products/1');
    expect(server.sent.last.$2, {'name': 'Kertas origami', 'category_id': null, 'sku': null, 'barcode': '8991216072245', 'sell_price': 3500, 'buy_price': 2000, 'min_stock': 5});
    expect(find.text('Rincian Produk'), findsOneWidget);
    expect(find.text('Rp1.500 · 42,9%'), findsOneWidget);
    expect(find.text('18 pcs'), findsOneWidget);
  });

  testWidgets('kasir tidak melihat modal dan tombol kelola', (tester) async {
    await _open(tester, role: 'cashier');
    expect(find.text('Harga modal'), findsNothing);
    expect(find.text('Tambah\nStok'), findsNothing);
    expect(find.text('Lihat lengkap'), findsOneWidget);
  });

  testWidgets('tanpa internet tetap menampilkan data di perangkat', (tester) async {
    final server = await _open(tester, offline: true);
    expect(find.text('18 pcs'), findsOneWidget);
    expect(find.textContaining('Tidak bisa terhubung ke server.'), findsOneWidget);
    server.offline = false;
    await _tap(tester, find.text('Coba lagi'));
    expect(find.text('Rp2.000'), findsOneWidget);
  });

  for (final (width, scale) in [(320.0, 1.0), (360.0, 1.4), (800.0, 1.0)]) {
    testWidgets('rincian muat di lebar $width skala $scale', (tester) async {
      await _open(tester, width: width, scale: scale);
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('Lihat lengkap'));
      expect(tester.takeException(), isNull);
    });
  }
}
