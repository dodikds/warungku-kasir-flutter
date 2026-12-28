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

const _busy = 'Akun dengan Email ini sudah dipakai di HP lain saat ini, Anda tidak bisa masuk sistem saat ini';
const _store = FlutterSecureStorage();

class _Server implements HttpClientAdapter {
  bool offline = false;
  final calls = <(String, Object?, Object?)>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    if (offline) throw DioException.connectionError(requestOptions: o, reason: 'mati');
    calls.add((o.path, o.data, o.headers['Authorization']));
    ResponseBody json(int code, Object body) => ResponseBody.fromString(jsonEncode(body), code, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
    return o.path == 'login' ? json(409, {'message': _busy}) : json(200, {});
  }

  @override
  void close({bool force = false}) {}
}

const _session = {'token': 'lama', 'profile': '{"user":{"id":1,"email":"budi@toko.id"},"tenant":{"id":1,"name":"Toko"}}'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('warungku/device');
  setUp(() => messenger.setMockMethodCallHandler(channel, (_) async => 'hp-2'));
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  List<Override> server(_Server s) => [
        apiProvider.overrideWith((ref) => Api(() => _store.read(key: 'token'), () => ref.read(authProvider.notifier).expire())..dio.httpClientAdapter = s),
      ];

  testWidgets('akun dipakai di HP lain: peringatan dan tidak masuk', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final s = _Server();
    await tester.pumpWidget(ProviderScope(overrides: server(s), child: MaterialApp(theme: appTheme, home: const LoginScreen())));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'budi@toko.id');
    await tester.enterText(find.byType(TextField).last, 'rahasia123');
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    expect(find.text(_busy), findsOneWidget);
    expect(s.calls.single.$2, {'email': 'budi@toko.id', 'password': 'rahasia123', 'device_name': 'mobile', 'device_id': 'hp-2'});
    await tester.tap(find.text('Mengerti'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk ke WarungKu Kasir'), findsOneWidget);
    expect(await _store.read(key: 'token'), isNull);
  });

  test('keluar tanpa internet diselesaikan saat server terjangkau', () async {
    FlutterSecureStorage.setMockInitialValues({..._session});
    final s = _Server()..offline = true;
    final c = ProviderContainer(overrides: server(s));
    addTearDown(c.dispose);
    await c.read(authProvider.future);
    final auth = c.read(authProvider.notifier);
    await auth.logout();
    expect(c.read(authProvider).value, isNull);
    expect(await _store.read(key: 'leaving'), 'lama');
    s.offline = false;
    await auth.finishLeaving();
    expect(s.calls.single, ('logout', null, 'Bearer lama'));
    expect(await _store.read(key: 'leaving'), isNull);
  });

  test('tanpa ingat saya: sesi yang ditinggal ikut dilepas', () async {
    FlutterSecureStorage.setMockInitialValues({..._session, 'remember': '0'});
    final s = _Server();
    final c = ProviderContainer(overrides: server(s));
    addTearDown(c.dispose);
    expect(await c.read(authProvider.future), isNull);
    await c.read(authProvider.notifier).finishLeaving();
    expect(s.calls.single.$3, 'Bearer lama');
  });

  test('tanpa pengenal Android dipakai pengenal acak yang tetap', () async {
    messenger.setMockMethodCallHandler(channel, null);
    FlutterSecureStorage.setMockInitialValues({});
    final id = await deviceId();
    expect(id, isNotEmpty);
    expect(await deviceId(), id);
  });
}
