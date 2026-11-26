import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// One bar.
class BarEntry {
  final String label;
  final int value;
  final Color color;
  const BarEntry(this.label, this.value, this.color);
}

/// A simple vertical bar chart with values above and labels below (port of `BarChartView.java`).
class BarChart extends StatelessWidget {
  const BarChart({super.key, required this.entries, this.height = 160});

  final List<BarEntry> entries;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
        label: entries.map((e) => '${e.label}: ${e.value}').join(', '),
        child: SizedBox(height: height, width: double.infinity, child: CustomPaint(painter: _BarPainter(entries))),
      );
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.entries);

  final List<BarEntry> entries;

  @override
  void paint(Canvas canvas, Size size) {
    if (entries.isEmpty) return;
    const barGap = 20.0, labelGap = 6.0, topPadding = 28.0, radius = 4.0;

    TextPainter text(String s, double fontSize, Color color, FontWeight weight) => TextPainter(
          text: TextSpan(
              text: s, style: TextStyle(fontFamily: 'GoogleSans', fontSize: fontSize, color: color, fontWeight: weight)),
          textDirection: TextDirection.ltr,
        )..layout();

    final labelHeight = text('Ag', 12, AppColors.chartLabel, FontWeight.w400).height;
    final baselineY = size.height - labelHeight - labelGap;
    final chartHeight = baselineY - topPadding;
    final maxValue = max(1, entries.map((e) => e.value).reduce(max));
    final n = entries.length;
    final barWidth = (size.width - barGap * (n + 1)) / n;

    canvas.drawLine(Offset(0, baselineY), Offset(size.width, baselineY),
        Paint()
          ..color = AppColors.chartBaseline
          ..strokeWidth = 1);

    var x = barGap;
    for (final e in entries) {
      final barHeight = max(e.value / maxValue * chartHeight, 2.0);
      final top = baselineY - barHeight;
      canvas.drawRRect(
        RRect.fromRectAndCorners(Rect.fromLTRB(x, top, x + barWidth, baselineY),
            topLeft: const Radius.circular(radius), topRight: const Radius.circular(radius)),
        Paint()..color = e.color,
      );
      final cx = x + barWidth / 2;
      final value = text('${e.value}', 14, AppColors.chartValue, FontWeight.w700);
      value.paint(canvas, Offset(cx - value.width / 2, top - value.height - 4));
      final label = text(e.label, 12, AppColors.chartLabel, FontWeight.w400);
      label.paint(canvas, Offset(cx - label.width / 2, size.height - label.height));
      x += barWidth + barGap;
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.entries.length != entries.length ||
      Iterable.generate(entries.length).any((i) => old.entries[i].value != entries[i].value);
}
