import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Pure GPU-driven animated studio hero showcase for the Clipax Pro paywall.
/// Renders orbiting nebula light, floating 3D-layered onion-skin canvas frames,
/// a continuously self-drawing glowing brush ribbon, levitating crown crest,
/// and celebratory spark bursts upon unlock.
class PremiumHeroStage extends StatefulWidget {
  final bool isCelebrating;

  const PremiumHeroStage({
    super.key,
    this.isCelebrating = false,
  });

  @override
  State<PremiumHeroStage> createState() => _PremiumHeroStageState();
}

class _PremiumHeroStageState extends State<PremiumHeroStage>
    with TickerProviderStateMixin {
  late final AnimationController _loopController;
  late final AnimationController _celebrationController;

  @override
  void initState() {
    super.initState();
    _loopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5600),
    )..repeat();

    _celebrationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (widget.isCelebrating) {
      _celebrationController.forward(from: 0.0);
    }
  }

  @override
  void didUpdateWidget(covariant PremiumHeroStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCelebrating && !oldWidget.isCelebrating) {
      _celebrationController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _loopController.dispose();
    _celebrationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 176,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: Listenable.merge([_loopController, _celebrationController]),
        builder: (context, _) {
          final double t = _loopController.value;
          final double theta = t * 2 * math.pi;
          final double hoverY = math.sin(theta * 2) * 4.5;

          return Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _StudioStagePainter(
                    progress: t,
                    celebration: _celebrationController.value,
                    isCelebrating: widget.isCelebrating,
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, hoverY),
                child: _buildCenterCrest(theta),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCenterCrest(double theta) {
    final double pulse = 0.5 + 0.5 * math.sin(theta * 2);
    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          colors: [
            Color(0xFFFFC145),
            Color(0xFFFF7A1A),
            Color(0xFFEC4899),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF7A1A).withValues(alpha: 0.38 + 0.22 * pulse),
            blurRadius: 24 + 8 * pulse,
            spreadRadius: 2,
          ),
          BoxShadow(
            color: const Color(0xFF8B5CF6).withValues(alpha: 0.25),
            blurRadius: 32,
            offset: const Offset(0, 6),
          ),
        ],
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.72),
          width: 2.0,
        ),
      ),
      child: Center(
        child: Icon(
          widget.isCelebrating
              ? Icons.verified_rounded
              : Icons.workspace_premium_rounded,
          color: Colors.white,
          size: 36,
        ),
      ),
    );
  }
}

class _StudioStagePainter extends CustomPainter {
  final double progress;
  final double celebration;
  final bool isCelebrating;

  const _StudioStagePainter({
    required this.progress,
    required this.celebration,
    required this.isCelebrating,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double theta = progress * 2 * math.pi;

    // 1. Multi-aura nebula orbs orbiting behind stacked studio frames
    final Offset orb1 = Offset(
      center.dx + math.cos(theta) * 58,
      center.dy + math.sin(theta) * 20,
    );
    final Offset orb2 = Offset(
      center.dx + math.cos(theta + math.pi) * 62,
      center.dy + math.sin(theta + math.pi) * 22,
    );

    canvas.drawCircle(
      orb1,
      64,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFF7A1A).withValues(alpha: 0.28),
            const Color(0xFFFF7A1A).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: orb1, radius: 64)),
    );
    canvas.drawCircle(
      orb2,
      58,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF8B5CF6).withValues(alpha: 0.28),
            const Color(0xFF8B5CF6).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: orb2, radius: 58)),
    );

    // 2. Concentric pulsing studio aperture rings
    for (int r = 0; r < 2; r++) {
      final double radius = 56.0 + r * 22.0 + math.sin(theta * 2 + r) * 3.0;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white.withValues(alpha: r == 0 ? 0.16 : 0.08),
      );
    }

    // 3. Three floating onion-skin animation frames tilting gently in 2.5D
    for (int f = 2; f >= 0; f--) {
      final double offsetPhase = theta - f * 0.45;
      final double shiftX = (f - 1) * 18.0 + math.cos(offsetPhase) * 3.0;
      final double shiftY = (f - 1) * -6.0 + math.sin(offsetPhase * 2) * 3.0;
      final double tilt = (f - 1) * 0.055 + math.sin(offsetPhase) * 0.025;

      canvas.save();
      canvas.translate(center.dx + shiftX, center.dy + shiftY);
      canvas.rotate(tilt);

      final RRect cardRect = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-76, -42, 152, 84),
        const Radius.circular(18),
      );

      final double alpha = f == 0 ? 0.16 : (f == 1 ? 0.09 : 0.05);
      canvas.drawRRect(
        cardRect,
        Paint()..color = Colors.white.withValues(alpha: alpha),
      );
      canvas.drawRRect(
        cardRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = f == 0 ? 1.4 : 1.0
          ..color = f == 0
              ? const Color(0xFFFFB038).withValues(alpha: 0.48)
              : Colors.white.withValues(alpha: 0.15),
      );
      canvas.restore();
    }

    // 4. Live flowing infinity Bezier brush stroke weaving across front frame
    final Path ribbon = Path();
    const int steps = 36;
    for (int i = 0; i <= steps; i++) {
      final double u = i / steps;
      final double x = center.dx - 92 + 184 * u;
      final double y = center.dy + math.sin(u * 4 * math.pi - theta * 2) * 16;
      if (i == 0) {
        ribbon.moveTo(x, y);
      } else {
        ribbon.lineTo(x, y);
      }
    }
    canvas.drawPath(
      ribbon,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: [
            const Color(0xFF38BDF8).withValues(alpha: 0.0),
            const Color(0xFF38BDF8).withValues(alpha: 0.75),
            const Color(0xFFFFB038).withValues(alpha: 0.90),
            const Color(0xFFEC4899).withValues(alpha: 0.0),
          ],
        ).createShader(
          Rect.fromCenter(center: center, width: 196, height: 48),
        ),
    );

    // 5. Orbiting stardust sparks around the frame
    const List<Color> sparkColors = [
      Color(0xFFFDE68A),
      Color(0xFF38BDF8),
      Color(0xFFF472B6),
      Color(0xFF34D399),
    ];
    for (int s = 0; s < 8; s++) {
      final double angle = theta + s * (math.pi / 4);
      final double rx = 104 + (s % 2) * 18;
      final double ry = 46 + (s % 3) * 10;
      final Offset pos = Offset(
        center.dx + rx * math.cos(angle),
        center.dy + ry * math.sin(angle),
      );
      final double twinkle = 0.45 + 0.55 * math.sin(theta * 3 + s).abs();
      canvas.drawCircle(
        pos,
        1.8 + (s % 2) * 0.9,
        Paint()..color = sparkColors[s % sparkColors.length].withValues(alpha: twinkle),
      );
    }

    // 6. Celebration confetti explosion upon purchase unlock
    if (isCelebrating && celebration > 0.0 && celebration < 1.0) {
      final double fade = (1.0 - celebration).clamp(0.0, 1.0);
      for (int k = 0; k < 16; k++) {
        final double angle = k * (2 * math.pi / 16);
        final double dist = 34.0 + 98.0 * Curves.easeOutCubic.transform(celebration);
        final Offset p = Offset(
          center.dx + math.cos(angle) * dist,
          center.dy + math.sin(angle) * dist + 14 * celebration * celebration,
        );
        canvas.drawCircle(
          p,
          3.4 * fade + 1.0,
          Paint()..color = sparkColors[k % sparkColors.length].withValues(alpha: fade),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StudioStagePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.celebration != celebration ||
      oldDelegate.isCelebrating != isCelebrating;
}
