import 'package:flutter_test/flutter_test.dart';
import 'package:warungku_kasir/core/dates.dart';
import 'package:warungku_kasir/core/money.dart';
import 'package:warungku_kasir/services/overview.dart';
import 'package:warungku_kasir/widgets/charts.dart';

import 'fakes.dart';

void main() {
  const kopi = (1, 'Kopi', 2, 12000);
  const teh = (2, 'Teh', 1, 4000);

  Overview local(List<Map<String, Object?>> rows, PeriodKind kind) {
    final p = Period(kind);
    final (from, to) = p.resolve(testNow);
    return Overview.fromJson(localOverview(rows, from, to, testNow), period: p, from: from, to: to, at: testNow);
  }

  test('hari ini dibandingkan dengan kemarin sampai jam yang sama', () {
    final o = local([
      saleRow(DateTime(2026, 12, 26, 9, 10), [kopi, teh]),
      saleRow(DateTime(2026, 12, 26, 13), [kopi]),
      saleRow(DateTime(2026, 12, 25, 10), [teh]),
      saleRow(DateTime(2026, 12, 25, 15), [kopi]), // setelah jam 13.01: tidak ikut
      saleRow(DateTime(2026, 12, 19, 8), [teh]),
    ], PeriodKind.today);
    expect((o.current.total, o.current.count, o.current.qty, o.current.products), (52000, 2, 5, 2));
    expect(o.current.average, 26000);
    expect(o.previous.total, 4000);
    expect(o.lastWeek!.total, 4000);
    expect(o.hourly[9], 28000);
    expect(o.week.map((d) => d.total), [0, 0, 0, 0, 0, 28000, 52000]);
    expect(o.best.first.name, 'Kopi');
    // Tidak diketahui di perangkat, jadi bukan 0.
    expect((o.current.profit, o.current.expenses, o.unpaidCount, o.lowStock), (null, null, null, null));

    final chart = ChartData.of(o);
    expect(chart.main.last.dy, 52000);
    expect(chart.main.last.dx, closeTo(13.0167, .001));
    expect(chart.compare!.last.dy, 4000);
  });

  test('7 hari dan bulan ini', () {
    final rows = [
      saleRow(DateTime(2026, 12, 20), [kopi]), // tengah malam hari pertama
      saleRow(DateTime(2026, 12, 19, 12), [teh]),
      saleRow(DateTime(2026, 12, 19, 23, 59), [teh]), // lewat batas jam pembanding
    ];
    final week = local(rows, PeriodKind.week);
    expect((week.current.total, week.previous.total, week.daily.length), (24000, 4000, 7));
    expect(ChartData.of(week).main.first.dy, 24000);
    expect(local(rows, PeriodKind.month).current.total, 32000);
  });

  test('grafik aman tepat setelah tengah malam', () {
    final at = DateTime(2026, 12, 26, 0, 5);
    final day = dateOnly(at);
    final o = Overview.fromJson(localOverview([], day, day, at), period: const Period(PeriodKind.today), from: day, to: day, at: at);
    final c = ChartData.of(o);
    expect(c.maxX, greaterThan(c.minX));
    expect(c.main.length, c.compare!.length);
  });

  test('format', () {
    expect([0, 50000, 100000, 999400, 999600, 1250000, 25000000, 3000000000].map(rpShort), ['0', '50 rb', '100 rb', '999 rb', '1 jt', '1,3 jt', '25 jt', '3 M']);
    expect([0, 100000, 130000, 1250000, 7000000].map((v) => niceMax(v.toDouble())), [100000, 100000, 200000, 2000000, 8000000]);
    expect(rangeText(DateTime(2026, 12, 20), DateTime(2026, 12, 26)), '20 sampai 26 Desember 2026');
    expect(rangeText(DateTime(2026, 11, 28), DateTime(2026, 12, 4)), '28 November sampai 4 Desember 2026');
    expect(compareText(5, 5, 'kemarin', rp), 'sama dengan kemarin');
    expect(compareText(1000, 3000, 'kemarin', rp), 'turun Rp2.000 dari kemarin');
  });
}
