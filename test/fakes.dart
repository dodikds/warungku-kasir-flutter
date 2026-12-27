import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:warungku_kasir/core/api.dart';
import 'package:warungku_kasir/core/db.dart';
import 'package:warungku_kasir/models.dart';
import 'package:warungku_kasir/providers.dart';

final testNow = DateTime(2026, 12, 26, 13, 1);

Map<String, Object?> saleRow(DateTime at, List<(int, String, int, int)> items) => {
      'created_at': at.toIso8601String(),
      'payload': jsonEncode({
        'items': [for (final (id, _, qty, price) in items) {'product_id': id, 'qty': qty, 'price': price}],
      }),
      'receipt': jsonEncode({
        'items': [for (final (_, name, qty, price) in items) {'name': name, 'qty': qty, 'price': price, 'total': qty * price}],
        'total': items.fold<int>(0, (t, i) => t + i.$3 * i.$4),
      }),
    };

class FakeDb implements LocalDb {
  FakeDb([this.rows = const []]);

  final List<Map<String, Object?>> rows;

  @override
  Future<List<Map<String, Object?>>> salesSince(Profile who, DateTime from) async => rows;
  @override
  Future<int> queuedCount(Profile who) async => 0;
  @override
  Future<List<Map<String, dynamic>>> queued(Profile who) async => [];
  @override
  Future<List<Map<String, Object?>>> sales(Profile who) async => [];
  @override
  Future<void> replaceProducts(List<Product> items, int tenantId) async {}
  @override
  Future<List<Product>> products([String query = '', bool lowestStockFirst = false]) async => const [Product(id: 1, name: 'Kopi Susu', sku: 'PRD001', price: 12000, stock: 50)];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeAuth extends AuthNotifier {
  @override
  Future<Profile?> build() async => _profile;
  @override
  Future<void> refreshProfile() async {}

  static final _profile = Profile(
    {'id': 1, 'name': 'Budi', 'role': 'owner'},
    {'id': 1, 'name': 'outlet utama', 'active_until': '2099-01-01T00:00:00Z'},
  );
}

/// [overview] null = server tidak bisa dihubungi.
class FakeServer implements HttpClientAdapter {
  FakeServer(this.overview);

  final Map<String, dynamic>? overview;
  final requests = <Uri>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? _, Future<void>? __) async {
    requests.add(options.uri);
    if (overview == null) throw DioException.connectionError(requestOptions: options, reason: 'mati');
    final multiDay = options.queryParameters['from'] != options.queryParameters['to'];
    final body = options.path == 'products' ? {'data': <Object>[], 'last_page': 1} : {...overview!, if (multiDay) 'daily': overview!['week'], if (multiDay) 'previous_hourly': null, if (multiDay) 'last_week': null};
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
  }

  @override
  void close({bool force = false}) {}
}

List<Override> fakeOverrides(FakeServer server, {FakeDb? db}) => [
      dbProvider.overrideWithValue(db ?? FakeDb()),
      authProvider.overrideWith(FakeAuth.new),
      clockProvider.overrideWithValue(() => testNow),
      apiProvider.overrideWithValue(Api(() async => null, () {})..dio.httpClientAdapter = server),
    ];

Map<String, dynamic> serverOverview({bool empty = false}) {
  Map<String, dynamic> stats(int total, int count) =>
      {'total': total, 'count': count, 'qty': count * 2, 'products': count > 3 ? 3 : count, 'cash_in': total, 'expenses': empty ? 0 : 150000, 'profit': total ~/ 3};
  List<int> hours(Map<int, int> m) => [for (var h = 0; h < 24; h++) empty ? 0 : m[h] ?? 0];
  return {
    'current': empty ? stats(0, 0) : stats(1250000, 24),
    'previous': empty ? stats(0, 0) : stats(1100000, 20),
    'last_week': stats(0, 0),
    'hourly': hours({8: 150000, 9: 200000, 10: 100000, 11: 250000, 12: 550000}),
    'previous_hourly': hours({8: 100000, 9: 300000, 11: 300000, 12: 400000}),
    'daily': <Object>[],
    'week': [for (var d = 20; d <= 26; d++) {'date': '2026-12-$d', 'total': empty ? 0 : (d == 26 ? '1250000' : (d - 19) * 300000)}],
    'best': empty ? <Object>[] : [{'name': 'Kopi Susu', 'qty': '30', 'total': '360000'}, {'name': 'Es Teh', 'qty': 12, 'total': 48000}],
    'unpaid': {'count': empty ? 0 : 2, 'total': empty ? 0 : 45000},
    'low_stock': empty ? 0 : 3,
    'expenses': empty ? <Object>[] : [{'code': 'PB-1', 'supplier': 'Toko Grosir', 'note': null, 'total': 150000}],
  };
}
