import '../core/api.dart';
import '../core/db.dart';
import '../models.dart';

class SyncService {
  SyncService(this.api, this.db);

  final Api api;
  final LocalDb db;
  Future<int> _tail = Future.value(0);

  /// Kirim antrean lalu segarkan katalog. Mengembalikan jumlah transaksi yang ditolak.
  /// Panggilan bersamaan diantrekan, supaya transaksi yang baru disimpan tidak terlewat.
  Future<int> run(Profile who) => _tail = _tail.catchError((Object _) => 0).then((_) => _run(who));

  Future<int> _run(Profile who) async {
    var rejected = 0;
    final queue = await db.queued(who);
    for (var i = 0; i < queue.length; i += 50) {
      final end = i + 50 < queue.length ? i + 50 : queue.length;
      final res = await api.dio.post<Map<String, dynamic>>('sync/sales', data: {'sales': queue.sublist(i, end)});
      for (final r in res.data!['results'] as List) {
        final ok = r['ok'] as bool;
        if (!ok) rejected++;
        await db.mark(r['client_uuid'] as String, ok: ok, code: r['code'] as String?, error: r['error'] as String?);
      }
    }
    await pullProducts(who);
    return rejected;
  }

  Future<void> pullProducts(Profile who) async {
    final all = <Product>[];
    var page = 1;
    var last = 1;
    do {
      final res = await api.dio.get<Map<String, dynamic>>('products', queryParameters: {'per_page': 500, 'page': page});
      all.addAll((res.data!['data'] as List).map((e) => Product.fromMap(Map<String, dynamic>.from(e as Map))));
      last = res.data!['last_page'] as int;
    } while (page++ < last);
    await db.replaceProducts(all, who.tenantId);
  }
}
