import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'detection.dart';

class OverlayPainter extends CustomPainter {
  final List<Detection> detections;
  final Size imageSize;
  final Size screenSize;

  OverlayPainter({
    required this.detections,
    required this.imageSize,
    required this.screenSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (detections.isEmpty || imageSize.width <= 0 || imageSize.height <= 0) {
      return;
    }

    final fit = _calculateContainFit(
      source: imageSize,
      destination: size,
    );

    final boxPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..color = Colors.greenAccent;

    for (final d in detections) {
      final rect = Rect.fromLTRB(
        fit.left + d.x1 * fit.scaleX,
        fit.top + d.y1 * fit.scaleY,
        fit.left + d.x2 * fit.scaleX,
        fit.top + d.y2 * fit.scaleY,
      );

      canvas.drawRect(rect, boxPaint);

      final label = '${d.className} ${(d.score * 100).toStringAsFixed(0)}%';
      final textPainter = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final labelLeft = rect.left
          .clamp(0.0, math.max(0.0, size.width - textPainter.width - 8))
          .toDouble();
      final labelTop = math.max(0.0, rect.top - textPainter.height - 6);

      final bgRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          labelLeft,
          labelTop,
          textPainter.width + 8,
          textPainter.height + 4,
        ),
        const Radius.circular(4),
      );

      canvas.drawRRect(
        bgRect,
        Paint()..color = Colors.greenAccent.withValues(alpha: 0.8),
      );

      textPainter.paint(canvas, Offset(labelLeft + 4, labelTop + 2));
    }
  }

  @override
  bool shouldRepaint(covariant OverlayPainter oldDelegate) {
    return oldDelegate.detections != detections ||
        oldDelegate.imageSize != imageSize ||
        oldDelegate.screenSize != screenSize;
  }

  _FitResult _calculateContainFit({
    required Size source,
    required Size destination,
  }) {
    final sourceAspect = source.width / source.height;
    final destinationAspect = destination.width / destination.height;

    if (destinationAspect > sourceAspect) {
      final scale = destination.height / source.height;
      final renderedWidth = source.width * scale;
      final left = (destination.width - renderedWidth) / 2;
      return _FitResult(
        left: left,
        top: 0,
        scaleX: scale,
        scaleY: scale,
      );
    } else {
      final scale = destination.width / source.width;
      final renderedHeight = source.height * scale;
      final top = (destination.height - renderedHeight) / 2;
      return _FitResult(
        left: 0,
        top: top,
        scaleX: scale,
        scaleY: scale,
      );
    }
  }
}

class _FitResult {
  final double left;
  final double top;
  final double scaleX;
  final double scaleY;

  const _FitResult({
    required this.left,
    required this.top,
    required this.scaleX,
    required this.scaleY,
  });
}
