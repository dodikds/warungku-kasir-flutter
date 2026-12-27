import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../core/theme.dart';
import '../services/overview.dart';

/// Titik grafik: x bebas (jam atau indeks hari), y dalam rupiah.
class ChartData {
  const ChartData({required this.main, this.compare, required this.minX, required this.maxX, required this.ticks, required this.xLabel, required this.mainName, this.compareName});

  final List<Offset> main;
  final List<Offset>? compare;
  final double minX;
  final double maxX;
  final Map<double, String> ticks;
  final String Function(double x) xLabel;
  final String mainName;
  final String? compareName;

  /// Satu hari: omzet kumulatif per jam. Beberapa hari: omzet per hari.
  factory ChartData.of(Overview o) {
    if (!o.singleDay) {
      final n = o.daily.length;
      final step = math.max(1, (n / 4).ceil());
      return ChartData(
        main: [for (final (i, d) in o.daily.indexed) Offset(i.toDouble(), d.total.toDouble())],
        minX: 0,
        maxX: math.max(1, n - 1).toDouble(),
        ticks: {for (var i = 0; i < n; i += step) i.toDouble(): '${o.daily[i].date.day} ${shortMonth(o.daily[i].date)}'},
        xLabel: (x) => '${o.daily[x.round()].date.day} ${shortMonth(o.daily[x.round()].date)}',
        mainName: 'Penjualan',
      );
    }
    final end = o.isToday ? o.at.hour + o.at.minute / 60 : 24.0;
    var start = math.min(8, end.floor());
    for (final hours in [o.hourly, o.previousHourly!]) {
      final first = hours.indexWhere((v) => v > 0);
      if (first >= 0) start = math.min(start, first);
    }
    List<Offset> cumulative(List<int> hours) {
      var sum = 0;
      final points = [Offset(start.toDouble(), 0)];
      for (var h = start; h < 24 && h < end; h++) {
        sum += hours[h];
        points.add(Offset(math.min(h + 1.0, end), sum.toDouble()));
      }
      return points;
    }

    final maxX = math.max(end, start + 1.0);
    return ChartData(
      main: cumulative(o.hourly),
      compare: cumulative(o.previousHourly!),
      minX: start.toDouble(),
      maxX: maxX,
      ticks: {for (var h = start; h <= maxX; h += maxX - start > 16 ? 6 : maxX - start > 3 ? 4 : 1) h.toDouble(): two(h)},
      xLabel: (x) => 'sampai ${two(x.floor())}.${two(((x - x.floor()) * 60).round())}',
      mainName: o.isToday ? 'Hari ini' : 'Tanggal ini',
      compareName: o.isToday ? 'Kemarin' : 'Hari sebelumnya',
    );
  }
}

/// Batas atas sumbu yang enak dibaca (1/2/5 × 10ⁿ), minimal 100 rb.
double niceMax(double value) {
  if (value <= 100000) return 100000;
  final unit = math.pow(10, (math.log(value) / math.ln10).floor()).toDouble();
  for (final m in const [1, 2, 4, 5, 6, 8, 10]) {
    if (value <= m * unit) return m * unit;
  }
  return 10 * unit;
}

class SalesLineChart extends StatefulWidget {
  const SalesLineChart({super.key, required this.data});

  final ChartData data;

  @override
  State<SalesLineChart> createState() => _SalesLineChartState();
}

class _SalesLineChartState extends State<SalesLineChart> {
  int? _picked;

  @override
  void didUpdateWidget(SalesLineChart old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _picked = null;
  }

  void _pick(double dx, double width) {
    final d = widget.data;
    final x = d.minX + (dx - _LinePainter.left) / (width - _LinePainter.left - _LinePainter.right) * (d.maxX - d.minX);
    var best = 0;
    for (var i = 1; i < d.main.length; i++) {
      if ((d.main[i].dx - x).abs() < (d.main[best].dx - x).abs()) best = i;
    }
    setState(() => _picked = best);
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Grafik penjualan. Tekan "Lihat tabel" untuk angka lengkap.',
        child: LayoutBuilder(
          builder: (_, box) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (e) => _pick(e.localPosition.dx, box.maxWidth),
            onHorizontalDragUpdate: (e) => _pick(e.localPosition.dx, box.maxWidth),
            onHorizontalDragEnd: (_) => setState(() => _picked = null),
            child: CustomPaint(size: Size(box.maxWidth, 250), painter: _LinePainter(widget.data, _picked)),
          ),
        ),
      );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.d, this.picked);

  static const left = 46.0;
  static const right = 6.0;
  static const _top = 14.0;
  static const _bottom = 28.0;

  final ChartData d;
  final int? picked;

  static TextPainter _text(String s, {double size = 11.5, Color color = const Color(0xD9FFFFFF), FontWeight weight = FontWeight.w500}) =>
      TextPainter(text: TextSpan(text: s, style: TextStyle(fontFamily: 'Figtree', fontSize: size, color: color, fontWeight: weight, height: 1.3)), textDirection: TextDirection.ltr)..layout();

  @override
  void paint(Canvas canvas, Size size) {
    // Dengan pembanding, sisakan ruang di atas titik tertinggi untuk dua label.
    final maxY = niceMax([...d.main, ...?d.compare].fold(0.0, (m, p) => math.max(m, p.dy)) * (d.compare == null ? 1.15 : 1.45));
    final plot = Rect.fromLTRB(left, _top, size.width - right, size.height - _bottom);
    Offset at(Offset p) => Offset(plot.left + (p.dx - d.minX) / (d.maxX - d.minX) * plot.width, plot.bottom - p.dy / maxY * plot.height);

    final grid = Paint()
      ..color = const Color(0x40FFFFFF)
      ..strokeWidth = 1;
    for (final v in [0.0, maxY / 2, maxY]) {
      final y = at(Offset(d.minX, v)).dy;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final t = _text(rpShort(v));
      t.paint(canvas, Offset(plot.left - 6 - t.width, y - t.height / 2));
    }
    for (final e in d.ticks.entries) {
      final t = _text(e.value);
      final x = at(Offset(e.key, 0)).dx - t.width / 2;
      t.paint(canvas, Offset(x.clamp(0, size.width - t.width), plot.bottom + 8));
    }

    Path path(List<Offset> points) => Path()..addPolygon(points.map(at).toList(), false);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path(d.main), stroke..color = Colors.white..strokeWidth = 2.5);
    final compare = d.compare;
    if (compare != null) {
      stroke
        ..color = const Color(0xFFA7D8D1)
        ..strokeWidth = 1.5;
      for (final m in path(compare).computeMetrics()) {
        for (var s = 0.0; s < m.length; s += 10) {
          canvas.drawPath(m.extractPath(s, math.min(s + 6, m.length)), stroke);
        }
      }
    }

    final i = picked ?? d.main.length - 1;
    final main = at(d.main[i]);
    if (picked != null) canvas.drawLine(Offset(main.dx, plot.top), Offset(main.dx, plot.bottom), grid);
    canvas.drawCircle(main, 5, Paint()..color = C.teal);
    canvas.drawCircle(main, 3.5, Paint()..color = Colors.white);

    // Label ditumpuk di atas titik tertinggi supaya tidak menutupi garis, titik, maupun jam.
    final labels = [
      (y: main.dy, text: _text('${d.mainName} ${rpShort(d.main[i].dy)}', size: 12.5, color: C.tealDark, weight: FontWeight.w700), fill: Colors.white),
      if (compare != null) (y: at(compare[i]).dy, text: _text('${d.compareName} ${rpShort(compare[i].dy)}', size: 12.5, color: Colors.white, weight: FontWeight.w700), fill: const Color(0xFF003F38)),
    ];
    if (labels.length == 2 && labels[1].y < labels[0].y) labels.insert(0, labels.removeAt(1));
    const h = 23.0;
    const gap = 4.0;
    final bottom = labels.first.y - 9;
    final tops = [for (var n = 0; n < labels.length; n++) math.max(n * (h + gap), bottom - h - (labels.length - 1 - n) * (h + gap))];
    var lowest = size.height;
    for (final (n, l) in labels.indexed) {
      final w = l.text.width + 16;
      final x = (main.dx - (picked == null ? w : w / 2)).clamp(plot.left, size.width - right - w);
      final rect = Rect.fromLTWH(x, tops[n], w, h);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(7)), Paint()..color = l.fill);
      l.text.paint(canvas, Offset(x + 8, tops[n] + (h - l.text.height) / 2));
      lowest = math.min(lowest, tops[n]);
    }
    if (picked != null) {
      final t = _text(d.xLabel(d.main[i].dx), color: Colors.white);
      final x = (main.dx - t.width / 2).clamp(plot.left, size.width - t.width);
      t.paint(canvas, Offset(x, lowest >= t.height + 2 ? lowest - t.height - 2 : tops.last + h + 2));
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.d != d || old.picked != picked;
}

/// Tujuh batang; hari terakhir disorot, ketuk batang lain untuk melihat nilainya.
class WeekBars extends StatefulWidget {
  const WeekBars({super.key, required this.days, required this.lastIsToday});

  final List<DayTotal> days;
  final bool lastIsToday;

  @override
  State<WeekBars> createState() => _WeekBarsState();
}

class _WeekBarsState extends State<WeekBars> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final max = widget.days.fold(0, (m, d) => math.max(m, d.total));
    final active = _picked ?? widget.days.length - 1;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, d) in widget.days.indexed)
        Expanded(
          child: Semantics(
            button: true,
            label: '${dayName(d.date)} ${longDate(d.date)}, ${rp(d.total)}',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _picked = i),
              child: Column(children: [
                SizedBox(
                  height: 140,
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    if (i == active) FittedBox(child: Text(rpShort(d.total), maxLines: 1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.ink))),
                    const SizedBox(height: 4),
                    Container(
                      width: 22,
                      height: d.total == 0 ? 2 : math.max(4, 112 * d.total / max),
                      decoration: BoxDecoration(
                        color: d.total == 0 ? C.line : (i == active ? C.teal : const Color(0xFF8CC5BD)),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 8),
                Text(
                  '${widget.lastIsToday && i == widget.days.length - 1 ? 'Hari\nini' : shortDay(d.date)}\n${d.date.day}\n${shortMonth(d.date)}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, height: 1.25, color: i == active ? C.ink : C.sub, fontWeight: i == active ? FontWeight.w700 : FontWeight.w500),
                ),
              ]),
            ),
          ),
        ),
    ]);
  }
}

/// Omzet per jam, dari jam pertama sampai jam terakhir yang ada penjualan.
class HourBars extends StatelessWidget {
  const HourBars({super.key, required this.hours});

  final List<int> hours;

  @override
  Widget build(BuildContext context) {
    final first = hours.indexWhere((v) => v > 0);
    if (first < 0) return const SizedBox.shrink();
    final last = hours.lastIndexWhere((v) => v > 0);
    final max = hours.reduce(math.max);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (var h = first; h <= last; h++)
        Expanded(
          child: Tooltip(
            message: '${two(h)}.00: ${rp(hours[h])}',
            triggerMode: TooltipTriggerMode.tap,
            child: Column(children: [
              Container(
                constraints: const BoxConstraints(maxWidth: 24),
                margin: const EdgeInsets.symmetric(horizontal: 1),
                height: hours[h] == 0 ? 2 : math.max(4, 80 * hours[h] / max),
                decoration: BoxDecoration(color: hours[h] == max ? C.teal : const Color(0xFF8CC5BD), borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
              ),
              const SizedBox(height: 4),
              Text(last - first < 12 || (h - first) % 3 == 0 ? two(h) : '', maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: const TextStyle(fontSize: 11, color: C.sub)),
            ]),
          ),
        ),
    ]);
  }
}
