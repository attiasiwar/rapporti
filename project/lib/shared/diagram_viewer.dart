import 'dart:math' as math;
import 'package:flutter/material.dart';

class DiagramViewer extends StatelessWidget {
  const DiagramViewer({
    super.key,
    required this.graph,
    this.height = 400,
    this.showBorder = true,
  });

  final Map<String, dynamic> graph;
  final double height;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final width = (graph['width'] as num?)?.toDouble() ?? 800;
    final canvasHeight = (graph['height'] as num?)?.toDouble() ?? 460;

    return Container(
      height: height,
      decoration: showBorder
          ? BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            )
          : const BoxDecoration(color: Color(0xFFF8FAFC)),
      clipBehavior: Clip.antiAlias,
      child: InteractiveViewer(
        constrained: false,
        boundaryMargin: const EdgeInsets.all(64),
        minScale: 0.25,
        maxScale: 3.0,
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: width,
            height: canvasHeight,
            child: CustomPaint(
              size: Size(width, canvasHeight),
              painter: _DrawIoPainter(graph),
            ),
          ),
        ),
      ),
    );
  }
}

void showDiagramFullscreen(BuildContext context, Map<String, dynamic> graph) {
  final title = (graph['title'] as String?) ?? 'Diagramme';
  showDialog(
    context: context,
    builder: (ctx) => Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ),
        body: Padding(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(
            builder: (context, constraints) => DiagramViewer(
              graph: graph,
              height: constraints.maxHeight,
              showBorder: true,
            ),
          ),
        ),
      ),
    ),
  );
}

Color _parseHexColor(String? hex, Color fallback) {
  if (hex == null || hex.isEmpty) return fallback;
  final clean = hex.replaceFirst('#', '');
  if (clean.length != 6) return fallback;
  final value = int.tryParse('FF$clean', radix: 16);
  return value == null ? fallback : Color(value);
}

class _NodePalette {
  const _NodePalette(this.fill, this.stroke);
  final Color fill;
  final Color stroke;
}

const Map<String, _NodePalette> _palettes = {
  'actor': _NodePalette(Color(0xFFEEF2FF), Color(0xFF4F46E5)),
  'start': _NodePalette(Color(0xFFDCFCE7), Color(0xFF16A34A)),
  'end': _NodePalette(Color(0xFFFEE2E2), Color(0xFFDC2626)),
  'process': _NodePalette(Colors.white, Color(0xFF4F46E5)),
  'service': _NodePalette(Color(0xFFEEF2FF), Color(0xFF4338CA)),
  'decision': _NodePalette(Color(0xFFFEF3C7), Color(0xFFD97706)),
  'database': _NodePalette(Color(0xFFE0F2FE), Color(0xFF0284C7)),
  'document': _NodePalette(Color(0xFFF3E8FF), Color(0xFF7C3AED)),
};

class _DrawIoPainter extends CustomPainter {
  _DrawIoPainter(this.graph);
  final Map<String, dynamic> graph;

  @override
  void paint(Canvas canvas, Size size) {
    // Background + draw.io style dot grid
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFF8FAFC),
    );
    final dotPaint = Paint()..color = const Color(0xFFCBD5E1);
    for (double x = 12; x < size.width; x += 24) {
      for (double y = 12; y < size.height; y += 24) {
        canvas.drawCircle(Offset(x, y), 1.1, dotPaint);
      }
    }

    // Diagram title
    final title = (graph['title'] as String?) ?? '';
    if (title.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0F172A),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width - 48);
      tp.paint(canvas, const Offset(24, 14));
    }

    // Groups / swimlanes
    final groups = (graph['groups'] as List?) ?? const [];
    for (final raw in groups) {
      final g = raw as Map;
      final rect = Rect.fromLTWH(
        (g['x'] as num).toDouble(),
        (g['y'] as num).toDouble(),
        (g['w'] as num).toDouble(),
        (g['h'] as num).toDouble(),
      );
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(14));
      final color = _parseHexColor(g['color'] as String?, const Color(0xFFEEF2FF));
      canvas.drawRRect(rrect, Paint()..color = color.withAlpha(170));
      _drawDashedRRect(
        canvas,
        rrect,
        Paint()
          ..color = const Color(0xFF94A3B8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      final gLabel = TextPainter(
        text: TextSpan(
          text: (g['label'] as String?) ?? '',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Color(0xFF334155),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: rect.width - 28);
      gLabel.paint(canvas, Offset(rect.left + 14, rect.top + 10));
    }

    // Edges
    final direction = (graph['direction'] as String?) ?? 'LR';
    final edges = (graph['edges'] as List?) ?? const [];
    final edgePaint = Paint()
      ..color = const Color(0xFF475569)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    for (final raw in edges) {
      final e = raw as Map;
      final p1 = Offset((e['x1'] as num).toDouble(), (e['y1'] as num).toDouble());
      final p2 = Offset((e['x2'] as num).toDouble(), (e['y2'] as num).toDouble());

      final path = Path()..moveTo(p1.dx, p1.dy);
      Offset c1;
      Offset c2;
      if (direction == 'LR') {
        final mx = (p1.dx + p2.dx) / 2;
        c1 = Offset(mx, p1.dy);
        c2 = Offset(mx, p2.dy);
      } else {
        final my = (p1.dy + p2.dy) / 2;
        c1 = Offset(p1.dx, my);
        c2 = Offset(p2.dx, my);
      }
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
      canvas.drawPath(path, edgePaint);

      // Arrowhead oriented along end tangent
      final tangent = p2 - c2;
      final angle = tangent.distance > 0.01
          ? math.atan2(tangent.dy, tangent.dx)
          : math.atan2(p2.dy - p1.dy, p2.dx - p1.dx);
      const arrowSize = 10.0;
      final a1 = Offset(
        p2.dx - arrowSize * math.cos(angle - math.pi / 6),
        p2.dy - arrowSize * math.sin(angle - math.pi / 6),
      );
      final a2 = Offset(
        p2.dx - arrowSize * math.cos(angle + math.pi / 6),
        p2.dy - arrowSize * math.sin(angle + math.pi / 6),
      );
      final arrowPath = Path()
        ..moveTo(p2.dx, p2.dy)
        ..lineTo(a1.dx, a1.dy)
        ..lineTo(a2.dx, a2.dy)
        ..close();
      canvas.drawPath(arrowPath, Paint()..color = const Color(0xFF475569));

      // Edge label pill
      final label = (e['label'] as String?)?.trim() ?? '';
      if (label.isNotEmpty) {
        final mid = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
        final tp = TextPainter(
          text: TextSpan(
            text: label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
            ),
          ),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
        )..layout(maxWidth: 160);
        final pill = RRect.fromRectAndRadius(
          Rect.fromCenter(center: mid, width: tp.width + 16, height: tp.height + 6),
          const Radius.circular(10),
        );
        canvas.drawRRect(pill, Paint()..color = Colors.white);
        canvas.drawRRect(
          pill,
          Paint()
            ..color = const Color(0xFFCBD5E1)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
        tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
      }
    }

    // Nodes
    final nodes = (graph['nodes'] as List?) ?? const [];
    for (final raw in nodes) {
      final n = raw as Map;
      final type = (n['type'] as String?) ?? 'process';
      final palette = _palettes[type] ?? _palettes['process']!;
      final rect = Rect.fromLTWH(
        (n['x'] as num).toDouble(),
        (n['y'] as num).toDouble(),
        (n['w'] as num).toDouble(),
        (n['h'] as num).toDouble(),
      );
      _paintNode(canvas, rect, type, (n['label'] as String?) ?? '', palette);
    }
  }

  void _paintNode(
    Canvas canvas,
    Rect rect,
    String type,
    String label,
    _NodePalette palette,
  ) {
    final fillPaint = Paint()..color = palette.fill;
    final strokePaint = Paint()
      ..color = palette.stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    final shadowPaint = Paint()
      ..color = const Color(0x180F172A)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    double textTopOffset = 0;

    if (type == 'actor') {
      final cx = rect.center.dx;
      final y = rect.top;
      canvas.drawCircle(Offset(cx, y + 18), 11, fillPaint);
      canvas.drawCircle(Offset(cx, y + 18), 11, strokePaint);
      final limb = Paint()
        ..color = palette.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(cx, y + 29), Offset(cx, y + 52), limb);
      canvas.drawLine(Offset(cx - 16, y + 38), Offset(cx + 16, y + 38), limb);
      canvas.drawLine(Offset(cx, y + 52), Offset(cx - 13, y + 68), limb);
      canvas.drawLine(Offset(cx, y + 52), Offset(cx + 13, y + 68), limb);
      textTopOffset = 32;
    } else if (type == 'database') {
      const ry = 11.0;
      final body = Path()
        ..moveTo(rect.left, rect.top + ry)
        ..lineTo(rect.left, rect.bottom - ry)
        ..arcToPoint(
          Offset(rect.right, rect.bottom - ry),
          radius: Radius.elliptical(rect.width / 2, ry),
          clockwise: false,
        )
        ..lineTo(rect.right, rect.top + ry)
        ..close();
      canvas.drawPath(body.shift(const Offset(0, 2)), shadowPaint);
      canvas.drawPath(body, fillPaint);
      canvas.drawPath(body, strokePaint);
      final topEllipse = Rect.fromLTWH(rect.left, rect.top, rect.width, ry * 2);
      canvas.drawOval(topEllipse, Paint()..color = const Color(0xFFBAE6FD));
      canvas.drawOval(topEllipse, strokePaint);
      textTopOffset = 8;
    } else if (type == 'decision') {
      final diamond = Path()
        ..moveTo(rect.center.dx, rect.top)
        ..lineTo(rect.right, rect.center.dy)
        ..lineTo(rect.center.dx, rect.bottom)
        ..lineTo(rect.left, rect.center.dy)
        ..close();
      canvas.drawPath(diamond.shift(const Offset(0, 2)), shadowPaint);
      canvas.drawPath(diamond, fillPaint);
      canvas.drawPath(diamond, strokePaint);
    } else if (type == 'start' || type == 'end') {
      final pill = RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2));
      canvas.drawRRect(pill.shift(const Offset(0, 2)), shadowPaint);
      canvas.drawRRect(pill, fillPaint);
      canvas.drawRRect(pill, strokePaint);
    } else if (type == 'document') {
      const wave = 10.0;
      final doc = Path()
        ..moveTo(rect.left, rect.top)
        ..lineTo(rect.right, rect.top)
        ..lineTo(rect.right, rect.bottom - wave)
        ..quadraticBezierTo(
          rect.left + rect.width * 0.75,
          rect.bottom + wave,
          rect.center.dx,
          rect.bottom - wave,
        )
        ..quadraticBezierTo(
          rect.left + rect.width * 0.25,
          rect.bottom - wave * 3,
          rect.left,
          rect.bottom - wave,
        )
        ..close();
      canvas.drawPath(doc.shift(const Offset(0, 2)), shadowPaint);
      canvas.drawPath(doc, fillPaint);
      canvas.drawPath(doc, strokePaint);
      textTopOffset = -4;
    } else {
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(12));
      canvas.drawRRect(rrect.shift(const Offset(0, 2)), shadowPaint);
      canvas.drawRRect(rrect, fillPaint);
      canvas.drawRRect(rrect, strokePaint);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(rect.left, rect.top + 10, 5, rect.height - 20),
          const Radius.circular(2.5),
        ),
        Paint()..color = palette.stroke,
      );
    }

    final maxTextW = type == 'decision' ? rect.width * 0.66 : rect.width - 20;
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF0F172A),
          height: 1.2,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 3,
      ellipsis: '…',
    )..layout(maxWidth: maxTextW);

    final offset = Offset(
      rect.center.dx - tp.width / 2,
      rect.center.dy - tp.height / 2 + textTopOffset,
    );
    tp.paint(canvas, offset);
  }

  void _drawDashedRRect(Canvas canvas, RRect rrect, Paint paint) {
    const dash = 6.0;
    const gap = 4.0;
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      double dist = 0;
      while (dist < metric.length) {
        final next = math.min(dist + dash, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist = next + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DrawIoPainter oldDelegate) =>
      oldDelegate.graph != graph;
}
