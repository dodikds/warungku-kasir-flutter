import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warungku_kasir/core/theme.dart';
import 'package:warungku_kasir/providers.dart';
import 'package:warungku_kasir/screens/login.dart';
import 'package:warungku_kasir/screens/register.dart';
import 'package:warungku_kasir/widgets/brand.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('Figtree')..addFont(rootBundle.load('assets/fonts/Figtree.ttf'))).load();
  });

  testWidgets('centang ingat saya, lupa kata sandi, dan daftar', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final opened = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/url_launcher'), (call) async {
      opened.add((call.arguments as Map)['url'] as String);
      return true;
    });
    await tester.pumpWidget(ProviderScope(child: MaterialApp(theme: appTheme, home: const LoginScreen())));
    await tester.pumpAndSettle();
    bool? checked() => tester.widget<Checkbox>(find.byType(Checkbox)).value;
    expect(checked(), isTrue);
    await tester.tap(find.text('Ingat saya'));
    await tester.pumpAndSettle();
    expect(checked(), isFalse);

    await tester.tap(find.text('Daftar sekarang'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(opened, isEmpty);
    await tester.ensureVisible(find.text('Masuk di sini'));
    await tester.tap(find.text('Masuk di sini'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lupa kata sandi?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('minta pemilik toko'), findsOneWidget);
    await tester.tap(find.text('Hubungi WhatsApp'));
    await tester.pumpAndSettle();
    expect(opened.last, startsWith('https://wa.me/6281233457482?text=Halo%2C%20saya%20lupa%20kata%20sandi'));

    await tester.tap(find.text('WhatsApp'));
    await tester.pumpAndSettle();
    expect(opened.last, startsWith('https://wa.me/6281233457482?text=Halo%2C%20saya%20butuh%20bantuan'));
    expect(opened, hasLength(2));
  });

  for (final (remember, stays) in [(null, true), ('1', true), ('0', false)]) {
    test('sesi saat aplikasi dibuka lagi, ingat saya = $remember', () async {
      FlutterSecureStorage.setMockInitialValues({
        'token': 't',
        'profile': '{"user":{"id":1},"tenant":{"id":1,"name":"Toko"}}',
        if (remember != null) 'remember': remember,
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(await container.read(authProvider.future), stays ? isNotNull : isNull);
      expect(await const FlutterSecureStorage().read(key: 'token'), stays ? 't' : isNull);
    });
  }

  for (final (remember, kept) in [(null, true), ('1', true), ('0', false)]) {
    test('email setelah keluar, ingat saya = $remember', () async {
      FlutterSecureStorage.setMockInitialValues({'token': 't', 'profile': '{"user":{"id":1,"email":"budi@toko.id"},"tenant":{"id":1,"name":"Toko"}}'});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(authProvider.future);
      // Ditulis setelah sesi terbaca; '0' saat aplikasi dibuka langsung menghapus sesi.
      if (remember != null) await const FlutterSecureStorage().write(key: 'remember', value: remember);
      await container.read(authProvider.notifier).expire();
      expect(await const FlutterSecureStorage().read(key: 'last_email'), kept ? 'budi@toko.id' : isNull);
      expect(await const FlutterSecureStorage().read(key: 'token'), isNull);
    });
  }

  testWidgets('akun yang diingat tampil sebagai kartu dan bisa diganti', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'last_email': 'budi@toko.id'});
    await tester.pumpWidget(ProviderScope(child: MaterialApp(theme: appTheme, home: const LoginScreen())));
    await tester.pumpAndSettle();
    expect(find.text('Masuk sebagai'), findsOneWidget);
    expect(find.text('budi@toko.id'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget); // hanya kata sandi
    expect(tester.getBottomLeft(find.text('budi@toko.id')).dy, lessThan(tester.getTopLeft(find.byType(TextField)).dy));

    bool hidden() => tester.widget<TextField>(find.byType(TextField)).obscureText;
    expect(hidden(), isTrue);
    await tester.tap(find.text('Lihat'));
    await tester.pumpAndSettle();
    expect(hidden(), isFalse);

    await tester.tap(find.textContaining('Ganti akun'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk sebagai'), findsNothing);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(await const FlutterSecureStorage().read(key: 'last_email'), isNull);
  });

  for (final (width, scale) in [(320.0, 1.0), (360.0, 1.4), (800.0, 1.0)]) {
    testWidgets('logo tampil dan muat di lebar $width dengan skala huruf $scale', (tester) async {
      tester.view
        ..physicalSize = Size(width * 2, 1600)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      FlutterSecureStorage.setMockInitialValues({if (width != 800) 'last_email': 'nama.yang.sangat.panjang@contoh-toko.id'});
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme,
          builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
          home: const LoginScreen(),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(BrandLogo), findsOneWidget);
      expect(find.text('Masuk'), findsOneWidget);
      final title = find.text('Masuk ke WarungKu Kasir');
      expect(tester.getCenter(title).dx, closeTo(width / 2, 1));
      expect(tester.getTopLeft(title).dy, greaterThan(tester.getBottomLeft(find.byType(BrandLogo)).dy));
      expect(tester.getBottomLeft(title).dy, lessThan(tester.getTopLeft(find.byType(TextField).first).dy));
      expect(tester.takeException(), isNull);
    });
  }
}
