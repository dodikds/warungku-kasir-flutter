import 'dart:convert';

import '../core/dates.dart';

enum PeriodKind { today, week, month, custom }

class Period {
  const Period(this.kind, [this.from, this.to]);

  final PeriodKind kind;
  final DateTime? from;
  final DateTime? to;

  /// Tanggal awal & akhir (keduanya ikut dihitung). Dihitung saat dipakai supaya "hari ini" tidak basi.
  (DateTime, DateTime) resolve(DateTime now) {
    final today = dateOnly(now);
    return switch (kind) {
      PeriodKind.today => (today, today),
      PeriodKind.week => (addDays(today, -6), today),
      PeriodKind.month => (DateTime(now.year, now.month), today),
      PeriodKind.custom => (dateOnly(from!), dateOnly(to!)),
    };
  }
}

class Stats {
  const Stats({required this.total, required this.count, required this.qty, required this.products, required this.cashIn, this.expenses, this.profit});

  final int total;
  final int count;
  final int qty;
  final int products;
  final int cashIn;

  /// null = tidak tersedia (peran kasir, atau sedang offline).
  final int? expenses;
  final int? profit;

  int get average => count == 0 ? 0 : (total / count).round();

  factory Stats.fromJson(Map<String, dynamic> j) => Stats(
        total: _int(j['total']),
        count: _int(j['count']),
        qty: _int(j['qty']),
        products: _int(j['products']),
        cashIn: _int(j['cash_in']),
        expenses: j['expenses'] == null ? null : _int(j['expenses']),
        profit: j['profit'] == null ? null : _int(j['profit']),
      );
}

typedef DayTotal = ({DateTime date, int total});
typedef BestItem = ({String name, int qty, int total});
typedef Expense = ({String code, String? supplier, String? note, int total});

class Overview {
  const Overview({
    required this.period,
    required this.from,
    required this.to,
    required this.at,
    required this.current,
    required this.previous,
    required this.lastWeek,
    required this.hourly,
    required this.previousHourly,
    required this.daily,
    required this.week,
    required this.best,
    required this.unpaidCount,
    required this.unpaidTotal,
    required this.lowStock,
    required this.expenses,
    this.offlineReason,
  });

  final Period period;
  final DateTime from;
  final DateTime to;

  /// Saat data diambil.
  final DateTime at;
  final Stats current;
  final Stats previous;
  final Stats? lastWeek;
  final List<int> hourly;
  final List<int>? previousHourly;
  final List<DayTotal> daily;
  final List<DayTotal> week;
  final List<BestItem> best;
  final int? unpaidCount;
  final int? unpaidTotal;
  final int? lowStock;
  final List<Expense>? expenses;

  /// Terisi bila angka hanya dari perangkat ini.
  final String? offlineReason;

  bool get singleDay => isoDate(from) == isoDate(to);
  bool get isToday => singleDay && isoDate(from) == isoDate(at);

  factory Overview.fromJson(Map<String, dynamic> j, {required Period period, required DateTime from, required DateTime to, required DateTime at, String? offlineReason}) {
    List<Map<String, dynamic>> rows(Object? v) => [for (final e in v as List? ?? const []) Map<String, dynamic>.from(e as Map)];
    Map<String, dynamic> map(Object? v) => Map<String, dynamic>.from(v as Map);
    List<int> ints(Object? v) => [for (final e in v as List) _int(e)];
    List<DayTotal> days(Object? v) => [for (final e in rows(v)) (date: DateTime.parse(e['date'] as String), total: _int(e['total']))];
    final unpaid = j['unpaid'] as Map?;
    return Overview(
      period: period,
      from: from,
      to: to,
      at: at,
      offlineReason: offlineReason,
      current: Stats.fromJson(map(j['current'])),
      previous: Stats.fromJson(map(j['previous'])),
      lastWeek: j['last_week'] == null ? null : Stats.fromJson(map(j['last_week'])),
      hourly: ints(j['hourly']),
      previousHourly: j['previous_hourly'] == null ? null : ints(j['previous_hourly']),
      daily: days(j['daily']),
      week: days(j['week']),
      best: [for (final e in rows(j['best'])) (name: e['name'] as String, qty: _int(e['qty']), total: _int(e['total']))],
      unpaidCount: unpaid == null ? null : _int(unpaid['count']),
      unpaidTotal: unpaid == null ? null : _int(unpaid['total']),
      lowStock: j['low_stock'] == null ? null : _int(j['low_stock']),
      expenses: j['expenses'] == null
          ? null
          : [for (final e in rows(j['expenses'])) (code: e['code'] as String, supplier: e['supplier'] as String?, note: e['note'] as String?, total: _int(e['total']))],
    );
  }
}

/// SUM() dari MySQL bisa tiba sebagai teks.
int _int(Object? v) => v is num ? v.round() : num.parse('$v').round();

typedef _LocalSale = ({DateTime at, Map<String, dynamic> payload, Map<String, dynamic> receipt});

/// Ringkasan dari tabel `sales` lokal, dengan bentuk yang sama seperti respons `dashboard/overview`.
/// Laba, pembelian, nota ditahan, dan stok minimum tidak disimpan di perangkat, jadi null.
Map<String, dynamic> localOverview(List<Map<String, Object?>> rows, DateTime from, DateTime to, DateTime now) {
  final sales = [
    for (final r in rows)
      (
        at: DateTime.parse(r['created_at'] as String),
        payload: jsonDecode(r['payload'] as String) as Map<String, dynamic>,
        receipt: jsonDecode(r['receipt'] as String) as Map<String, dynamic>,
      ),
  ];
  final days = dayCount(from, to);
  final dayEnd = addDays(to, 1);
  final end = now.isBefore(dayEnd) ? now : dayEnd;
  // Akhir periode ikut dihitung bila tepat "sekarang", tapi tengah malam milik hari berikutnya.
  List<_LocalSale> pick(int shift) {
    final start = addDays(from, -shift);
    final stop = addDays(end, -shift);
    return sales.where((s) => !s.at.isBefore(start) && (s.at.isBefore(stop) || (end == now && s.at == stop))).toList();
  }

  int sum(Iterable<_LocalSale> list) => list.fold(0, (t, s) => t + _int(s.receipt['total']));

  final current = pick(0);
  final previous = pick(days);

  Map<String, dynamic> stats(List<_LocalSale> list) {
    final items = [for (final s in list) ...s.payload['items'] as List];
    return {
      'total': sum(list),
      'count': list.length,
      'qty': items.fold<int>(0, (t, i) => t + _int((i as Map)['qty'])),
      'products': {for (final i in items) (i as Map)['product_id']}.length,
      'cash_in': sum(list),
    };
  }

  List<int> hourly(List<_LocalSale> list) => [for (var h = 0; h < 24; h++) sum(list.where((s) => s.at.hour == h))];
  List<Map<String, dynamic>> daily(DateTime start, int n) => [
        for (var i = 0; i < n; i++)
          {'date': isoDate(addDays(start, i)), 'total': sum(sales.where((s) => isoDate(s.at) == isoDate(addDays(start, i))))},
      ];

  final best = <String, Map<String, dynamic>>{};
  for (final s in current) {
    for (final i in s.receipt['items'] as List) {
      final row = best.putIfAbsent((i as Map)['name'] as String, () => {'name': i['name'], 'qty': 0, 'total': 0});
      row['qty'] = (row['qty'] as int) + _int(i['qty']);
      row['total'] = (row['total'] as int) + _int(i['total']);
    }
  }
  final ranked = best.values.toList()..sort((a, b) => (b['qty'] as int).compareTo(a['qty'] as int));

  return {
    'current': stats(current),
    'previous': stats(previous),
    'last_week': days == 1 ? stats(pick(7)) : null,
    'hourly': hourly(current),
    'previous_hourly': days == 1 ? hourly(previous) : null,
    'daily': days > 1 ? daily(from, days) : const <Map<String, dynamic>>[],
    'week': daily(addDays(to, -6), 7),
    'best': ranked.take(5).toList(),
  };
}

/// Teks pembanding untuk kartu angka, mis. "Naik Rp5.000 dari kemarin".
String compareText(int now, int before, String versus, String Function(num) format) {
  if (now == before) return 'sama dengan $versus';
  return '${now > before ? 'naik' : 'turun'} ${format((now - before).abs())} dari $versus';
}
