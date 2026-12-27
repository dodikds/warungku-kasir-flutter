import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warungku_kasir/core/theme.dart';
import 'package:warungku_kasir/screens/login.dart';
import 'package:warungku_kasir/widgets/brand.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('Figtree')..addFont(rootBundle.load('assets/fonts/Figtree.ttf'))).load();
  });

  for (final (width, scale) in [(320.0, 1.0), (360.0, 1.4), (800.0, 1.0)]) {
    testWidgets('logo tampil dan muat di lebar $width dengan skala huruf $scale', (tester) async {
      tester.view
        ..physicalSize = Size(width * 2, 1600)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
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
      expect(tester.takeException(), isNull);
    });
  }
}
