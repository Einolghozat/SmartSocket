import 'dart:math' as math;
import 'package:flutter/material.dart';

class Bulb extends StatelessWidget {
  const Bulb({super.key, required this.on, this.size = 56});
  final bool on;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = on ? const Color(0xFFFFD66E) : const Color(0xFF75858D);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: size, height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: on ? RadialGradient(colors: [
          color.withValues(alpha: .25), color.withValues(alpha: 0),
        ]) : null,
        boxShadow: on ? [
          BoxShadow(color: color.withValues(alpha: .16), blurRadius: size * .5, spreadRadius: 3),
        ] : [],
      ),
      child: CustomPaint(
        painter: _Rays(on ? color : Colors.transparent),
        child: Center(child: Icon(Icons.lightbulb_rounded, size: size * .6, color: color)),
      ),
    );
  }
}

class _Rays extends CustomPainter {
  _Rays(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * .44);
    final paint = Paint()..color = color..strokeWidth = 2.5..strokeCap = StrokeCap.round;
    for (final angle in [-160, -120, -90, -60, -20]) {
      final radians = angle * math.pi / 180;
      final direction = Offset(math.cos(radians), math.sin(radians));
      canvas.drawLine(center + direction * size.width * .35,
          center + direction * size.width * .43, paint);
    }
  }
  @override
  bool shouldRepaint(_Rays oldDelegate) => oldDelegate.color != color;
}

class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: 9, height: 9,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

