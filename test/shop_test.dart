import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warungku_kasir/core/api.dart';
import 'package:warungku_kasir/core/theme.dart';
import 'package:warungku_kasir/models.dart';
import 'package:warungku_kasir/providers.dart';
import 'package:warungku_kasir/screens/home.dart';
import 'package:warungku_kasir/screens/shop.dart';
import 'package:warungku_kasir/services/logo.dart';
import 'package:warungku_kasir/services/printer.dart';
import 'package:warungku_kasir/widgets/side_menu.dart';

import 'fakes.dart';

/// PNG 1x1 yang sah.
final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

Map<String, dynamic> _tenant() => {
      'id': 1, 'name': 'Dee Stone', 'active_until': '2099-01-01T00:00:00Z', 'business_type': 'shop', 'phone': '081233457482', 'email': null, 'address': 'Dusun Centong', //
      'region_code': '35.04.16.2001', 'region': 'Kel Ngentrong, Kec Campurdarat, Kabupaten Tulungagung, Prov Jawa Timur',
      'tax_percent': 0, 'receipt_width': 58, 'receipt_footer': null, 'allow_negative_stock': false, 'logo': null,
    };

class _Server implements HttpClientAdapter {
  bool offline = false;
  final puts = <Map<String, dynamic>>[];
  int logoLoads = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    if (offline) throw DioException.connectionError(requestOptions: o, reason: 'mati');
    ResponseBody json(Object body) => ResponseBody.fromString(jsonEncode(body), 200, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
    if (o.path == 'settings/logo') {
      logoLoads++;
      return ResponseBody.fromBytes(_png, 200);
    }
    if (o.method == 'PUT') {
      final form = Map<String, dynamic>.from(o.data as Map);
      puts.add(form);
      return json({..._tenant(), ...form, 'logo': form['logo_image'] == null ? null : 'baru.png'}..remove('logo_image'));
    }
    if (o.path == 'regions') return json({'data': [{'code': '33', 'name': 'Jawa Tengah'}, {'code': '35', 'name': 'Jawa Timur'}]});
    if (o.path == 'products') return json({'data': <Object>[], 'last_page': 1});
    if (o.path == 'me') return json({'user': _user('owner'), 'tenant': _tenant()});
    return json(serverOverview());
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _user(String role) => {'id': 1, 'name': 'Budi', 'email': 'budi@toko.id', 'role': role};

Future<(_Server, ProviderContainer)> _open(WidgetTester tester, {Widget? home, String role = 'owner', double width = 360, double scale = 1}) async {
  tester.view
    ..physicalSize = Size(width * 2, 1600)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  FlutterSecureStorage.setMockInitialValues({'token': 't', 'profile': jsonEncode({'user': _user(role), 'tenant': _tenant()})});
  final server = _Server();
  final container = ProviderContainer(overrides: [
    dbProvider.overrideWithValue(FakeDb()),
    apiProvider.overrideWithValue(Api(() async => null, () {})..dio.httpClientAdapter = server),
    pickImageProvider.overrideWithValue(() async => _png),
  ]);
  addTearDown(container.dispose);
  await container.read(authProvider.future);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
      home: home ?? ShopScreen(onMenu: () {}),
    ),
  ));
  await tester.pumpAndSettle();
  return (server, container);
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

String _value(WidgetTester tester, String label) => tester.widget<TextField>(find.byKey(ValueKey(label))).controller!.text;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Figtree')..addFont(rootBundle.load('assets/fonts/Figtree.ttf'))).load();
  });

  testWidgets('data toko terisi, semua tab tersimpan sekaligus', (tester) async {
    final (server, container) = await _open(tester);
    expect(_value(tester, 'Nama Toko'), 'Dee Stone');
    expect(_value(tester, 'Email'), 'budi@toko.id');
    for (final t in ['Prov Jawa Timur', 'Kabupaten Tulungagung', 'Kec Campurdarat', 'Kel Ngentrong', 'Unggah Gambar']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    await tester.enterText(find.byKey(const ValueKey('Nama Toko')), 'Warung Baru');
    await _tap(tester, find.text('Restoran'));
    await _tap(tester, find.text('Struk'));
    await _tap(tester, find.text('80 mm'));
    await tester.enterText(find.byKey(const ValueKey('Catatan Kaki')), 'Terima kasih');
    await tester.pumpAndSettle();
    expect(find.textContaining('Warung Baru'), findsOneWidget, reason: 'contoh struk ikut berubah');
    await _tap(tester, find.text('Pembayaran'));
    await tester.enterText(find.byKey(const ValueKey('Pajak')), '11,5');
    await _tap(tester, find.text('Tampilan'));
    await _tap(tester, find.text('Ringkas'));
    await _tap(tester, find.text('Stok'));
    await _tap(tester, find.byType(Switch));
    await _tap(tester, find.text('Simpan Perubahan'));

    expect(find.text('Perubahan toko disimpan.'), findsOneWidget);
    expect(server.puts.single, {
      'name': 'Warung Baru', 'business_type': 'restaurant', 'phone': '081233457482', 'email': 'budi@toko.id', 'address': 'Dusun Centong', //
      'receipt_footer': 'Terima kasih', 'receipt_width': 80, 'tax_percent': 11.5, 'allow_negative_stock': true,
    });
    final who = container.read(authProvider).value!;
    expect((who.shopName, who.taxPercent, who.receiptWidth), ('Warung Baru', 11.5, 80));
    expect(container.read(homePrefsProvider).value!.full, isFalse);
  });

  testWidgets('isian salah, ganti wilayah, dan tanpa internet', (tester) async {
    final (server, _) = await _open(tester);
    await tester.enterText(find.byKey(const ValueKey('Nama Toko')), ' ');
    await _tap(tester, find.text('Stok'));
    await _tap(tester, find.text('Simpan Perubahan'));
    expect(find.text('Nama toko wajib diisi.'), findsOneWidget);
    expect(find.text('Identitas Usaha'), findsOneWidget, reason: 'pindah ke tab yang salah');
    await tester.enterText(find.byKey(const ValueKey('Nama Toko')), 'Toko');
    await tester.pump(const Duration(seconds: 5)); // pesan sebelumnya menutup kolom paling bawah
    await _tap(tester, find.byKey(const ValueKey('Provinsi')));
    await tester.tap(find.text('Jawa Tengah'));
    await tester.pumpAndSettle();
    expect(find.text('Kel Ngentrong'), findsNothing);
    await _tap(tester, find.text('Simpan Perubahan'));
    expect(find.text('Pilih kota dulu.'), findsOneWidget);
    expect(server.puts, isEmpty);
  });

  testWidgets('gagal simpan mempertahankan isian, keluar bertanya dulu', (tester) async {
    final (server, _) = await _open(tester);
    await tester.enterText(find.byKey(const ValueKey('Nama Toko')), 'Toko');
    server.offline = true;
    await _tap(tester, find.text('Simpan Perubahan'));
    expect(find.text('Tidak bisa terhubung ke server.'), findsOneWidget);
    expect(_value(tester, 'Nama Toko'), 'Toko');
    await _tap(tester, find.byTooltip('Kembali'));
    expect(find.text('Buang perubahan?'), findsOneWidget);
    await _tap(tester, find.text('Lanjut mengubah'));
    expect(find.byType(ShopScreen), findsOneWidget);
  });

  testWidgets('unggah lalu hapus logo', (tester) async {
    final (server, container) = await _open(tester);
    await tester.ensureVisible(find.text('Unggah Gambar'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Unggah Gambar'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(find.text('Hapus logo'), findsOneWidget);
    await _tap(tester, find.text('Simpan Perubahan'));
    expect(base64Decode(server.puts.last['logo_image'] as String).sublist(1, 4), 'PNG'.codeUnits);
    expect(container.read(logoProvider).value, _png);
    expect(await const FlutterSecureStorage().read(key: 'logo'), startsWith('baru.png|'));

    await _tap(tester, find.text('Hapus logo'));
    await _tap(tester, find.text('Simpan Perubahan'));
    expect(server.puts.last.containsKey('logo_image'), isTrue);
    expect(server.puts.last['logo_image'], isNull);
    expect(find.text('Unggah Gambar'), findsOneWidget);
    expect(server.logoLoads, 1);
  });

  for (final (role, opens) in [('owner', true), ('cashier', false)]) {
    testWidgets('menu Toko untuk $role', (tester) async {
      await _open(tester, home: const HomeScreen(), role: role);
      // Server palsu selalu menjawab sebagai pemilik, jadi peran kasir dipasang setelah sinkron awal.
      if (!opens) {
        final c = ProviderScope.containerOf(tester.element(find.byType(HomeScreen)));
        c.read(authProvider.notifier).state = AsyncData(Profile(_user(role), _tenant()));
        await tester.pumpAndSettle();
      }
      await _tap(tester, find.byTooltip('Menu'));
      final menu = find.byType(SideMenu);
      await tester.enterText(find.descendant(of: menu, matching: find.byType(TextField)), 'ubah');
      await tester.pumpAndSettle();
      await _tap(tester, find.descendant(of: menu, matching: find.text('Toko')));
      expect(find.byType(ShopScreen), opens ? findsOneWidget : findsNothing);
      if (!opens) return expect(find.text('Hanya pemilik yang bisa mengubah toko.'), findsOneWidget);
      await _tap(tester, find.byTooltip('Menu').last);
      expect(find.byType(ShopScreen), findsNothing);
      expect(find.byTooltip('Tutup menu'), findsOneWidget);
    });
  }

  for (final (width, scale) in [(320.0, 1.0), (360.0, 1.4), (800.0, 1.0)]) {
    testWidgets('semua tab muat di lebar $width skala $scale', (tester) async {
      await _open(tester, width: width, scale: scale);
      for (final t in ['Struk', 'Pembayaran', 'Tampilan', 'Stok', 'Toko']) {
        await _tap(tester, find.text(t).first);
        expect(tester.takeException(), isNull, reason: t);
      }
    });
  }

  test('logo menjadi perintah cetak', () async {
    final bytes = await logoEscPos(_png);
    expect(bytes.sublist(0, 11), [0x1B, 0x61, 1, 0x1D, 0x76, 0x30, 0, 1, 0, 1, 0]);
    expect(bytes, hasLength(16));
  });

  test('alamat panjang di struk dipecah, tidak dipotong', () {
    final lines = Printer.lines({
      'shop': 'Toko', 'address': 'Jalan Raya Campurdarat Nomor 12 Dusun Centong Tulungagung', 'phone': '0812', 'footer': 'Baris satu\nBaris dua', //
      'width': 58, 'date': 'x', 'uuid': '12345678', 'items': <Object>[], 'discount': 0, 'tax': 0, 'total': 0, 'paid': 0, 'change': 0,
    });
    expect(lines.every((l) => l.length <= 32), isTrue);
    expect(lines.map((l) => l.trim()).join(' '), contains('Jalan Raya Campurdarat Nomor 12 Dusun Centong Tulungagung 0812'));
    expect(lines.last.trim(), 'Baris dua');
  });
}
