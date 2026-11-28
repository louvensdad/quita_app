import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../core/money.dart';
import '../domain/model.dart';

class ChartSeries {
  final String name;
  final List<int> points; // centavos, índice 0 = hoje
  final Color color;
  final bool dashed;
  const ChartSeries(this.name, this.points, this.color, {this.dashed = false});
}

/// Gráfico de saldo projetado com eixos, legenda, valor por toque e tabela equivalente acessível.
class FinancialChart extends StatefulWidget {
  const FinancialChart({super.key, required this.series, required this.now, this.hidden = false, this.height = 190, this.title = 'Saldo projetado'});
  final List<ChartSeries> series;
  final DateTime now;
  final bool hidden;
  final double height;
  final String title;
  @override
  State<FinancialChart> createState() => _FinancialChartState();
}

class _FinancialChartState extends State<FinancialChart> {
  int? _sel;
  bool _table = false;

  int get _n => widget.series.fold(0, (a, s) => math.max(a, s.points.length));
  String _label(int i) => i == 0 ? 'Hoje' : monthLabel(DateTime(widget.now.year, widget.now.month + i - 1, 1));
  String _v(int c) => widget.hidden ? r'R$ ••••' : brl(c);

  @override
  Widget build(BuildContext context) {
    final q = context.q;
    final n = _n;
    if (n < 2) return const SizedBox.shrink();
    final maxV = widget.series.expand((s) => s.points).fold(0, math.max);
    final summary = '${widget.title}: começa em ${_v(widget.series.first.points.first)} e chega a ${_v(widget.series.first.points.last)} em ${_label(widget.series.first.points.length - 1)}.';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 14, runSpacing: 4, children: [
        for (final s in widget.series)
          Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 10, height: 10, decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(3))), const SizedBox(width: 6), Text(s.name, style: context.t.bodySmall)]),
      ]),
      const SizedBox(height: 8),
      Semantics(
        label: summary,
        excludeSemantics: true,
        child: SizedBox(
          height: widget.height,
          child: LayoutBuilder(builder: (ctx, box) {
            const left = 52.0, bottom = 22.0;
            final w = box.maxWidth - left;
            void pick(Offset p) => setState(() => _sel = ((p.dx - left) / w * (n - 1)).round().clamp(0, n - 1));
            return GestureDetector(
              onTapDown: (d) => pick(d.localPosition),
              onHorizontalDragUpdate: (d) => pick(d.localPosition),
              child: CustomPaint(
                size: Size(box.maxWidth, widget.height),
                painter: _ChartPainter(widget.series, n, maxV, q.muted, q.stroke, _sel, left, bottom, [_label(0), _label((n - 1) ~/ 2), _label(n - 1)], widget.hidden),
              ),
            );
          }),
        ),
      ),
      if (_sel != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('${_label(_sel!)}: ${widget.series.map((s) => '${s.name} ${_sel! < s.points.length ? _v(s.points[_sel!]) : 'quitado'}').join(' · ')}', style: context.t.bodySmall?.copyWith(color: q.text)),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(onPressed: () => setState(() => _table = !_table), child: Text(_table ? 'Ocultar tabela' : 'Ver os números do gráfico')),
      ),
      if (_table)
        Table(
          columnWidths: const {0: FlexColumnWidth(1.2)},
          children: [
            TableRow(children: [Text('Mês', style: context.t.labelMedium), for (final s in widget.series) Text(s.name, style: context.t.labelMedium, textAlign: TextAlign.right)]),
            for (var i = 0; i < n; i += math.max(1, n ~/ 12))
              TableRow(children: [
                Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(_label(i), style: context.t.bodySmall)),
                for (final s in widget.series) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(i < s.points.length ? _v(s.points[i]) : 'quitado', style: context.t.bodySmall?.copyWith(color: q.text), textAlign: TextAlign.right)),
              ]),
          ],
        ),
    ]);
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.series, this.n, this.maxV, this.muted, this.grid, this.sel, this.left, this.bottom, this.xLabels, this.hidden);
  final List<ChartSeries> series;
  final int n, maxV;
  final Color muted, grid;
  final int? sel;
  final double left, bottom;
  final List<String> xLabels;
  final bool hidden;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height - bottom, w = size.width - left;
    final top = maxV <= 0 ? 1 : maxV;
    final tp = TextPainter(textDirection: TextDirection.ltr);
    void text(String s, Offset o, {TextAlign align = TextAlign.left}) {
      tp.text = TextSpan(text: s, style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 12, color: muted));
      tp.layout();
      final dx = align == TextAlign.right ? o.dx - tp.width : align == TextAlign.center ? o.dx - tp.width / 2 : o.dx;
      tp.paint(canvas, Offset(dx, o.dy - tp.height / 2));
    }

    final gp = Paint()..color = grid..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = h - h * i / 2;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), gp);
      text(hidden ? '••••' : brlShort((top * i / 2).round()), Offset(left - 6, y), align: TextAlign.right);
    }
    text(xLabels[0], Offset(left, h + 12));
    text(xLabels[1], Offset(left + w / 2, h + 12), align: TextAlign.center);
    text(xLabels[2], Offset(size.width, h + 12), align: TextAlign.right);
    Offset pt(int i, int v) => Offset(left + (n <= 1 ? 0 : w * i / (n - 1)), h - h * v / top);
    for (final s in series) {
      final path = Path();
      for (var i = 0; i < s.points.length; i++) {
        final p = pt(i, s.points[i]);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      if (!s.dashed && series.length == 1) {
        final area = Path.from(path)
          ..lineTo(pt(s.points.length - 1, 0).dx, h)
          ..lineTo(left, h)
          ..close();
        canvas.drawPath(area, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [s.color.withValues(alpha: .28), s.color.withValues(alpha: 0)]).createShader(Rect.fromLTWH(left, 0, w, h)));
      }
      final paint = Paint()..color = s.color..strokeWidth = 3..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
      if (s.dashed) {
        for (final m in path.computeMetrics()) {
          for (var d = 0.0; d < m.length; d += 12) {
            canvas.drawPath(m.extractPath(d, math.min(d + 6, m.length)), paint);
          }
        }
      } else {
        canvas.drawPath(path, paint);
      }
    }
    if (sel != null) {
      final x = left + (n <= 1 ? 0 : w * sel! / (n - 1));
      canvas.drawLine(Offset(x, 0), Offset(x, h), Paint()..color = muted..strokeWidth = 1);
      for (final s in series) {
        if (sel! < s.points.length) canvas.drawCircle(pt(sel!, s.points[sel!]), 5, Paint()..color = s.color);
      }
    }
  }

  @override
  bool shouldRepaint(_ChartPainter o) => true;
}
