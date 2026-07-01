import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Pattern indices
/// 0 = Solid (no drawing)
/// 1 = Grid
/// 2 = Dotted
/// 3 = Ruled Lines
/// 4 = Circuit

class NoteBackgroundPainter extends CustomPainter {
  final int pattern;
  final Color lineColor;

  NoteBackgroundPainter({required this.pattern, required this.lineColor});

  @override
  void paint(Canvas canvas, Size size) {
    if (pattern == 0) return; // Solid — nothing to draw

    switch (pattern) {
      case 1:
        _drawGrid(canvas, size);
        break;
      case 2:
        _drawDotted(canvas, size);
        break;
      case 3:
        _drawRuled(canvas, size);
        break;
      case 4:
        _drawCircuit(canvas, size);
        break;
    }
  }

  void _drawGrid(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor.withValues(alpha: 0.08)
      ..strokeWidth = 0.6;

    const spacing = 24.0;
    for (double x = spacing; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = spacing; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  void _drawDotted(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor.withValues(alpha: 0.15)
      ..style = PaintingStyle.fill;

    const spacing = 24.0;
    for (double x = spacing; x < size.width; x += spacing) {
      for (double y = spacing; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.1, paint);
      }
    }
  }

  void _drawRuled(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor.withValues(alpha: 0.10)
      ..strokeWidth = 0.7;

    const spacing = 28.0;
    for (double y = spacing; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    // Subtle left margin line
    final marginPaint = Paint()
      ..color = lineColor.withValues(alpha: 0.08)
      ..strokeWidth = 1.0;
    canvas.drawLine(const Offset(36, 0), Offset(36, size.height), marginPaint);
  }

  void _drawCircuit(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor.withValues(alpha: 0.09)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()
      ..color = lineColor.withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;

    final rng = math.Random(42); // Fixed seed for consistent layout

    // Generate a sparse circuit board pattern
    final List<Offset> nodes = [];
    for (int i = 0; i < 8; i++) {
      nodes.add(Offset(
        rng.nextDouble() * size.width,
        rng.nextDouble() * size.height,
      ));
    }

    // Draw L-shaped traces between adjacent nodes
    for (int i = 0; i < nodes.length - 1; i++) {
      final a = nodes[i];
      final b = nodes[i + 1];
      // Horizontal then vertical
      final mid = Offset(b.dx, a.dy);
      canvas.drawLine(a, mid, paint);
      canvas.drawLine(mid, b, paint);
      // Junction square at corner
      canvas.drawRect(
        Rect.fromCenter(center: mid, width: 4, height: 4),
        dotPaint,
      );
    }

    // Draw node circles
    for (final node in nodes) {
      canvas.drawCircle(node, 2.5, dotPaint);
      // Outer ring
      canvas.drawCircle(node, 5.0, paint);
    }
  }

  @override
  bool shouldRepaint(NoteBackgroundPainter old) =>
      old.pattern != pattern || old.lineColor != lineColor;
}
