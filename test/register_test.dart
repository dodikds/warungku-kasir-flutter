import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warungku_kasir/core/api.dart';
import 'package:warungku_kasir/core/theme.dart';
import 'package:warungku_kasir/providers.dart';
import 'package:warungku_kasir/screens/login.dart';
import 'package:warungku_kasir/screens/register.dart';

import 'fakes.dart';

class _Db extends FakeDb {
  @override
  Future<void> clearProducts() async {}
}

class _Server implements HttpClientAdapter {
  bool emailTaken = false;
  bool offline = false;
  bool unverified = false;
  bool resendFails = false;
  final posts = <String, Map<String, dynamic>>{};

  static const _regions = {
    '': [('35', 'Jawa Timur'), ('33', 'Jawa Tengah')],
    '35': [('35.04', 'Kabupaten Tulungagung')],
    '35.04': [('35.04.16', 'Campurdarat'), ('35.04.17', 'Bandung')],
    '35.04.16': [('35.04.16.2001', 'Ngentrong')],
  };

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    if (offline) throw DioException.connectionError(requestOptions: o, reason: 'mati');
    if (o.method == 'POST') posts[o.path] = Map<String, dynamic>.from(o.data as Map);
    final (int status, Object body) = switch (o.path) {
      'register/check' when emailTaken => (422, {'errors': {'email': ['email sudah dipakai.']}}),
      'register/check' => (204, ''),
      'register' when unverified => (201, {'code': 'email_unverified', 'email': 'budi@toko.id', 'message': 'Akun berhasil dibuat. Cek budi@toko.id.'}),
      'login' when unverified => (403, {'code': 'email_unverified', 'email': 'budi@toko.id', 'message': 'Email budi@toko.id belum diverifikasi.'}),
      'register/resend' when resendFails => (503, {'message': 'Email verifikasi belum bisa dikirim.'}),
      'register/resend' => (200, {'message': 'Email verifikasi dikirim ulang.'}),
      'register' => (201, {'token': 'baru', 'user': {'id': 9, 'email': 'budi@toko.id'}, 'tenant': {'id': 9, 'name': 'Toko budi'}}),
      'regions' => (200, {'data': [for (final (c, n) in _regions[o.queryParameters['parent'] ?? ''] ?? const <(String, String)>[]) {'code': c, 'name': n}]}),
      _ => (200, {'data': <Object>[], 'last_page': 1}),
    };
    return ResponseBody.fromString(body == '' ? '' : jsonEncode(body), status, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUpAll(() async {
    await (FontLoader('Figtree')..addFont(rootBundle.load('assets/fonts/Figtree.ttf'))).load();
  });

  Future<(_Server, ProviderContainer)> open(WidgetTester tester, {double width = 360, double scale = 1}) async {
    tester.view
      ..physicalSize = Size(width * 2, 1600)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});
    final server = _Server();
    final container = ProviderContainer(overrides: [
      dbProvider.overrideWithValue(_Db()),
      apiProvider.overrideWithValue(Api(() async => null, () {})..dio.httpClientAdapter = server),
    ]);
    addTearDown(container.dispose);
    await container.read(authProvider.future);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme,
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: const LoginScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Daftar sekarang'));
    await tester.tap(find.text('Daftar sekarang'));
    await tester.pumpAndSettle();
    return (server, container);
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester) async {
    for (final (k, v) in [('email', 'budi@toko.id'), ('username', 'budi'), ('phone', '0812-3456-7890'), ('password', 'rahasia123')]) {
      await tester.enterText(find.byKey(ValueKey(k)), v);
    }
  }

  Future<void> pick(WidgetTester tester, String level, String name) async {
    await tap(tester, find.byKey(ValueKey(level)));
    await tester.enterText(find.byType(TextField).last, name.substring(0, 5).toLowerCase());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, name));
    await tester.pumpAndSettle();
  }

  const levels = [('Provinsi', 'Jawa Timur'), ('Kota / Kabupaten', 'Kabupaten Tulungagung'), ('Kecamatan', 'Campurdarat'), ('Kelurahan', 'Ngentrong')];

  for (final (width, scale) in [(360.0, 1.0), (320.0, 1.3), (800.0, 1.0)]) {
    testWidgets('daftar lengkap tiga langkah, lebar $width skala $scale', (tester) async {
      final (server, container) = await open(tester, width: width, scale: scale);
      expect(find.text('Data akun'), findsOneWidget);
      await fill(tester);
      await tap(tester, find.text('Lanjut'));
      expect(server.posts['register/check'], {'email': 'budi@toko.id', 'username': 'budi', 'phone': '081234567890', 'password': 'rahasia123'});

      expect(find.text('Wilayah usaha'), findsOneWidget);
      for (final (level, name) in levels) {
        await pick(tester, level, name);
      }
      await tap(tester, find.text('Lanjut'));

      expect(find.text('Konfirmasi data'), findsOneWidget);
      expect(find.text('Kel Ngentrong, Kec Campurdarat, Kabupaten Tulungagung, Prov Jawa Timur'), findsOneWidget);
      expect(find.text('rahasia123'), findsNothing);
      await tap(tester, find.text('Daftar'));
      expect(server.posts.containsKey('register'), isFalse, reason: 'belum dicentang');
      await tap(tester, find.byType(Checkbox));
      await tap(tester, find.text('Daftar'));
      expect(server.posts['register'], {
        'email': 'budi@toko.id', 'username': 'budi', 'phone': '081234567890', 'password': 'rahasia123', //
        'village_code': '35.04.16.2001', 'device_name': 'mobile', 'device_id': 'hp-1',
      });
      expect(container.read(authProvider).valueOrNull?.shopName, 'Toko budi');
      expect(await const FlutterSecureStorage().read(key: 'token'), 'baru');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('akun baru harus verifikasi email sebelum masuk', (tester) async {
    final (server, container) = await open(tester, width: 320, scale: 1.3);
    server.unverified = true;
    await fill(tester);
    await tap(tester, find.text('Lanjut'));
    for (final (level, name) in levels) {
      await pick(tester, level, name);
    }
    await tap(tester, find.text('Lanjut'));
    await tap(tester, find.byType(Checkbox));
    await tap(tester, find.text('Daftar'));
    expect(find.text('Cek email Anda'), findsOneWidget);
    expect(find.text('Akun berhasil dibuat. Cek budi@toko.id.'), findsOneWidget);
    await tap(tester, find.text('Mengerti'));

    // Kembali ke halaman masuk dengan email terisi, tanpa sesi.
    expect(find.byType(RegisterScreen), findsNothing);
    expect(container.read(authProvider).valueOrNull, isNull);
    expect(await const FlutterSecureStorage().read(key: 'token'), isNull);
    expect(find.text('budi@toko.id'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'rahasia123');
    await tap(tester, find.text('Masuk'));
    expect(find.text('Email belum diverifikasi'), findsOneWidget);
    expect(find.text('Email budi@toko.id belum diverifikasi.'), findsOneWidget);
    server.resendFails = true;
    await tap(tester, find.text('Kirim ulang email'));
    expect(find.text('Email verifikasi belum bisa dikirim.'), findsOneWidget);
    server.resendFails = false;
    await tap(tester, find.text('Kirim ulang email'));
    expect(server.posts['register/resend'], {'email': 'budi@toko.id', 'password': 'rahasia123'});
    expect(find.text('Email verifikasi dikirim ulang.'), findsOneWidget);
    expect(container.read(authProvider).valueOrNull, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('isian salah dan email terpakai ditunjukkan di kolomnya', (tester) async {
    final (server, _) = await open(tester);
    await tap(tester, find.text('Lanjut'));
    expect(server.posts, isEmpty);
    expect(find.textContaining('Isi email yang benar'), findsOneWidget);
    expect(find.text('Isi 10 sampai 15 angka.'), findsOneWidget);
    await fill(tester);
    server.emailTaken = true;
    await tap(tester, find.text('Lanjut'));
    expect(find.text('email sudah dipakai.'), findsOneWidget);
    expect(find.text('Data akun'), findsOneWidget);
    server.offline = true;
    await tap(tester, find.text('Lanjut'));
    expect(find.text('Tidak bisa terhubung ke server.'), findsOneWidget);
  });

  testWidgets('ganti induk mengosongkan bawahannya, dan tombol kembali menjaga isian', (tester) async {
    final (server, _) = await open(tester);
    await fill(tester);
    await tap(tester, find.text('Lanjut'));
    await tester.tap(find.byKey(const ValueKey('Kecamatan')));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing, reason: 'terkunci sebelum provinsi dipilih');
    await tap(tester, find.text('Lanjut'));
    expect(find.text('Pilih provinsi dulu.'), findsOneWidget);
    for (final (level, name) in levels) {
      await pick(tester, level, name);
    }
    await pick(tester, 'Kecamatan', 'Bandung');
    expect(find.text('Ngentrong'), findsNothing);
    expect(find.text('Kabupaten Tulungagung'), findsOneWidget);

    // Gagal memuat daftar bisa dicoba lagi.
    server.offline = true;
    await tap(tester, find.byKey(const ValueKey('Kelurahan')));
    expect(find.text('Tidak bisa terhubung ke server.'), findsOneWidget);
    server.offline = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Tidak ditemukan.'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Data akun'), findsOneWidget);
    expect(find.text('budi@toko.id'), findsOneWidget);
    await tap(tester, find.text('Masuk di sini'));
    expect(find.byType(RegisterScreen), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('kode referal terisi dan ubah kembali ke kolomnya', (tester) async {
    final server = _Server();
    await tester.pumpWidget(ProviderScope(
      overrides: [apiProvider.overrideWithValue(Api(() async => null, () {})..dio.httpClientAdapter = server)],
      child: MaterialApp(theme: appTheme, home: const RegisterScreen(referral: 'TEMAN1')),
    ));
    await tester.pumpAndSettle();
    expect(find.text('TEMAN1'), findsOneWidget);
    await fill(tester);
    await tap(tester, find.text('Lanjut'));
    for (final (level, name) in levels) {
      await pick(tester, level, name);
    }
    await tap(tester, find.text('Lanjut'));
    await tap(tester, find.byKey(const ValueKey('ubah No. WhatsApp')));
    expect(tester.widget<TextField>(find.byKey(const ValueKey('phone'))).focusNode!.hasFocus, isTrue);
  });
}
