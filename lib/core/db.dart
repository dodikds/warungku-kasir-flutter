import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models.dart';

/// Cache produk + antrean transaksi. Antrean tidak pernah dihapus saat logout.
class LocalDb {
  LocalDb._(this.db);

  final Database db;

  static Future<LocalDb> open() async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), 'warungku.db'),
      version: 1,
      onCreate: (db, _) async {
        await db.execute('CREATE TABLE products(id INTEGER PRIMARY KEY, name TEXT NOT NULL, sku TEXT, barcode TEXT, sell_price INTEGER NOT NULL, stock INTEGER NOT NULL)');
        await db.execute('CREATE TABLE sales(client_uuid TEXT PRIMARY KEY, tenant_id INTEGER NOT NULL, user_id INTEGER NOT NULL, payload TEXT NOT NULL, receipt TEXT NOT NULL, status TEXT NOT NULL, error TEXT, code TEXT, created_at TEXT NOT NULL)');
      },
    );
    return LocalDb._(db);
  }

  Future<List<Product>> products([String query = '', bool lowestStockFirst = false]) async {
    final q = query.trim();
    final rows = await db.query(
      'products',
      where: q.isEmpty ? null : 'name LIKE ? OR sku = ? OR barcode = ?',
      whereArgs: q.isEmpty ? null : ['%$q%', q, q],
      orderBy: lowestStockFirst ? 'stock, name' : 'name',
      limit: 200,
    );
    return rows.map(Product.fromMap).toList();
  }

  Future<Product?> byCode(String code) async {
    final rows = await db.query('products', where: 'barcode = ? OR sku = ?', whereArgs: [code, code], limit: 1);
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  /// Ganti katalog, lalu kurangi lagi stok dari transaksi yang belum terkirim.
  Future<void> replaceProducts(List<Product> items, int tenantId) => db.transaction((tx) async {
        await tx.delete('products');
        final batch = tx.batch();
        for (final item in items) {
          batch.insert('products', item.toRow());
        }
        await batch.commit(noResult: true);
        final queued = await tx.query('sales', columns: ['payload'], where: "tenant_id = ? AND status != 'synced'", whereArgs: [tenantId]);
        for (final row in queued) {
          await _reduceStock(tx, jsonDecode(row['payload'] as String) as Map<String, dynamic>);
        }
      });

  Future<Product?> product(int id) async {
    final rows = await db.query('products', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  /// Perbarui data produk tanpa stoknya, yang mungkin sudah dikurangi penjualan yang belum terkirim.
  Future<void> updateProduct(Product item) => db.update('products', item.toRow()..remove('stock'), where: 'id = ?', whereArgs: [item.id]);

  Future<void> addStock(int id, int qty) => db.rawUpdate('UPDATE products SET stock = stock + ? WHERE id = ?', [qty, id]);

  /// Simpan satu produk yang baru dibuat di server.
  Future<void> putProduct(Product item) => db.insert('products', item.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> clearProducts() => db.delete('products');

  Future<void> saveSale(Profile who, Map<String, dynamic> payload, Map<String, dynamic> receipt) => db.transaction((tx) async {
        await tx.insert('sales', {
          'client_uuid': payload['client_uuid'],
          'tenant_id': who.tenantId,
          'user_id': who.userId,
          'payload': jsonEncode(payload),
          'receipt': jsonEncode(receipt),
          'status': 'pending',
          'created_at': DateTime.now().toIso8601String(),
        });
        await _reduceStock(tx, payload);
      });

  Future<void> _reduceStock(Transaction tx, Map<String, dynamic> payload) async {
    for (final item in payload['items'] as List) {
      await tx.rawUpdate('UPDATE products SET stock = stock - ? WHERE id = ?', [item['qty'], item['product_id']]);
    }
  }

  Future<List<Map<String, Object?>>> sales(Profile who) =>
      db.query('sales', where: 'tenant_id = ? AND user_id = ?', whereArgs: [who.tenantId, who.userId], orderBy: 'created_at DESC', limit: 200);

  /// Transaksi di perangkat ini sejak [from], tanpa yang ditolak server.
  Future<List<Map<String, Object?>>> salesSince(Profile who, DateTime from) => db.query(
        'sales',
        columns: ['payload', 'receipt', 'created_at'],
        where: "tenant_id = ? AND user_id = ? AND status != 'failed' AND created_at >= ?",
        whereArgs: [who.tenantId, who.userId, from.toIso8601String()],
      );

  Future<List<Map<String, dynamic>>> queued(Profile who) async {
    final rows = await db.query('sales', columns: ['payload'], where: "tenant_id = ? AND user_id = ? AND status != 'synced'", whereArgs: [who.tenantId, who.userId], orderBy: 'created_at');
    return rows.map((r) => jsonDecode(r['payload'] as String) as Map<String, dynamic>).toList();
  }

  Future<int> queuedCount(Profile who) async => (await queued(who)).length;

  Future<void> mark(String uuid, {required bool ok, String? code, String? error}) => db.update(
        'sales',
        {'status': ok ? 'synced' : 'failed', 'code': code, 'error': error},
        where: 'client_uuid = ?',
        whereArgs: [uuid],
      );
}
