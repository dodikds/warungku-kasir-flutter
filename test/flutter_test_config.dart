import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Dijalankan sebelum setiap berkas uji. Tanpa tiruan ini, permintaan pengenal ponsel tidak pernah dijawab di uji widget.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('warungku/device'), (_) async => 'hp-1'));
  await testMain();
}
