import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

void _label(Canvas canvas, String text, Offset at,
    {double maxWidth = 80, TextAlign align = TextAlign.left}) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
    textAlign: align,
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout(maxWidth: maxWidth);
  final dx = align == TextAlign.center
      ? at.dx - tp.width / 2
      : align == TextAlign.right
          ? at.dx - tp.width
          : at.dx;
  tp.paint(canvas, Offset(dx, at.dy));
}

void _dashedHLine(Canvas canvas, double y, double x1, double x2, Paint paint) {
  for (var x = x1; x < x2; x += 8) {
    canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, x2), y), paint);
  }
}

/// Simple bar chart with optional goal line. [labels] has one entry per value.
class BarChart extends StatelessWidget {
  const BarChart({
    super.key,
    required this.values,
    required this.labels,
    this.goal,
    this.height = 150,
  });

  final List<double> values;
  final List<String> labels;
  final double? goal;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _BarPainter(values, labels, goal)),
      );
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.values, this.labels, this.goal);

  final List<double> values;
  final List<String> labels;
  final double? goal;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const bottom = 18.0;
    final plotH = size.height - bottom;
    final maxV = math.max(values.reduce(math.max), goal ?? 0);
    final top = (maxV <= 0 ? 1 : maxV) * 1.1;
    final slot = size.width / values.length;
    final barW = slot * 0.6;

    for (var i = 0; i < values.length; i++) {
      final h = plotH * (values[i] / top).clamp(0.0, 1.0);
      final x = slot * i + (slot - barW) / 2;
      final paint = Paint()
        ..color = i == values.length - 1 ? AppColors.accentText : AppColors.accent;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x, plotH - h, barW, h), const Radius.circular(3)),
        paint,
      );
      if (i < labels.length) {
        _label(canvas, labels[i], Offset(slot * i + slot / 2, plotH + 4),
            maxWidth: slot, align: TextAlign.center);
      }
    }
    final g = goal;
    if (g != null && g > 0) {
      final y = plotH - plotH * (g / top).clamp(0.0, 1.0);
      _dashedHLine(canvas, y, 0, size.width,
          Paint()..color = AppColors.warning..strokeWidth = 1.2);
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.values != values || old.labels != labels || old.goal != goal;
}

class ChartPoint {
  const ChartPoint(this.day, this.value);

  final DateTime day;
  final double value;
}

/// Line chart over time; the y range is fitted to the data.
class LineChart extends StatelessWidget {
  const LineChart({super.key, required this.points, this.height = 170, this.unit = ''});

  final List<ChartPoint> points;
  final double height;
  final String unit;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _LinePainter(points, unit)),
      );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.points, this.unit);

  final List<ChartPoint> points;
  final String unit;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const left = 44.0, bottom = 18.0, topPad = 8.0;
    final w = size.width - left;
    final h = size.height - bottom - topPad;

    var lo = points.map((p) => p.value).reduce(math.min);
    var hi = points.map((p) => p.value).reduce(math.max);
    if (hi - lo < 0.5) {
      final mid = (hi + lo) / 2;
      lo = mid - 0.5;
      hi = mid + 0.5;
    }
    final pad = (hi - lo) * 0.1;
    lo -= pad;
    hi += pad;

    final t0 = points.first.day.millisecondsSinceEpoch.toDouble();
    final span = math.max(1.0, points.last.day.millisecondsSinceEpoch - t0);
    Offset at(ChartPoint p) => Offset(
          left + w * ((p.day.millisecondsSinceEpoch - t0) / span),
          topPad + h * (1 - (p.value - lo) / (hi - lo)),
        );

    final grid = Paint()..color = AppColors.border..strokeWidth = 1;
    for (final f in [0.0, 0.5, 1.0]) {
      final y = topPad + h * f;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), grid);
      final v = hi - (hi - lo) * f;
      _label(canvas, '${v.toStringAsFixed(1)}$unit', Offset(left - 6, y - 7),
          maxWidth: left - 6, align: TextAlign.right);
    }

    final line = Paint()
      ..color = AppColors.accent
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final o = at(points[i]);
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(path, line);
    if (points.length <= 40) {
      final dot = Paint()..color = AppColors.accentText;
      for (final p in points) {
        canvas.drawCircle(at(p), 3, dot);
      }
    }
    _label(canvas, shortDate(points.first.day), Offset(left, size.height - 14), maxWidth: 70);
    if (points.length > 1) {
      _label(canvas, shortDate(points.last.day), Offset(size.width, size.height - 14),
          maxWidth: 70, align: TextAlign.right);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.points != points || old.unit != unit;
}
