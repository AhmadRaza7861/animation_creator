import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/localization/app_localizations.dart';

/// Eye-catching animated Pro pill button for Home and studio headers.
/// Displays an orbiting molten-gold border glow, drifting starlight sparks,
/// and a sweeping light sheen when free; transitions into a sleek Pro Active
/// badge once unlocked.
class AnimatedProButton extends StatefulWidget {
  final bool isPro;
  final VoidCallback onTap;

  const AnimatedProButton({
    super.key,
    required this.isPro,
    required this.onTap,
  });

  @override
  State<AnimatedProButton> createState() => _AnimatedProButtonState();
}

class _AnimatedProButtonState extends State<AnimatedProButton>
    with TickerProviderStateMixin {
  late final AnimationController _orbitController;
  late final AnimationController _pulseController;
  late final AnimationController _pressController;
  late final Animation<double> _pressScale;

  @override
  void initState() {
    super.initState();
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 110),
    );
    _pressScale = Tween<double>(begin: 1.0, end: 0.93).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _orbitController.dispose();
    _pulseController.dispose();
    _pressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String label = context.tr('proBadgeLabel');

    return GestureDetector(
      onTapDown: (_) => _pressController.forward(),
      onTapUp: (_) {
        _pressController.reverse();
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      onTapCancel: () => _pressController.reverse(),
      child: ScaleTransition(
        scale: _pressScale,
        child: AnimatedBuilder(
          animation: Listenable.merge([_orbitController, _pulseController]),
          builder: (context, _) {
            if (widget.isPro) {
              return _buildActiveProPill(label);
            }
            return _buildUpgradePill(label);
          },
        ),
      ),
    );
  }

  Widget _buildActiveProPill(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFFBBF24).withValues(alpha: 0.7),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF59E0B).withValues(alpha: 0.18),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.workspace_premium_rounded,
            color: Color(0xFFFBBF24),
            size: 16,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(width: 4),
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: Color(0xFF10B981),
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUpgradePill(String label) {
    final double orbit = _orbitController.value;
    final double pulse = _pulseController.value;
    final double crownTilt = math.sin(orbit * 2 * math.pi) * 0.08;
    final double crownScale = 1.0 + 0.08 * pulse;

    return Container(
      padding: const EdgeInsets.all(1.8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: SweepGradient(
          center: Alignment.center,
          transform: GradientRotation(orbit * 2 * math.pi),
          colors: const [
            Color(0xFFFFB038),
            Color(0xFFFF5E28),
            Color(0xFFEC4899),
            Color(0xFF8B5CF6),
            Color(0xFFFFB038),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF6B00).withValues(alpha: 0.24 + 0.18 * pulse),
            blurRadius: 14 + 4 * pulse,
            spreadRadius: 0.5,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Core obsidian-to-amber luxury fill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF1A1026),
                    Color(0xFF2B1328),
                    Color(0xFF451914),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.rotate(
                    angle: crownTilt,
                    child: Transform.scale(
                      scale: crownScale,
                      child: const Icon(
                        Icons.workspace_premium_rounded,
                        color: Color(0xFFFBBF24),
                        size: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.9,
                    ),
                  ),
                ],
              ),
            ),

            // Diagonal glass light sweep across pill
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _PillSheenPainter(progress: orbit),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PillSheenPainter extends CustomPainter {
  final double progress;
  const _PillSheenPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    // Sweeps swiftly across the pill during the first 45% of each cycle
    if (progress > 0.55) return;
    final double t = progress / 0.55;
    final double x = -size.width * 0.6 + (size.width * 2.2) * t;

    final Rect band = Rect.fromLTWH(x, -size.height, size.width * 0.45, size.height * 3);
    final Paint sheenPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: 0.30),
          Colors.white.withValues(alpha: 0.0),
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(band);

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(0.35);
    canvas.translate(-size.width / 2, -size.height / 2);
    canvas.drawRect(band, sheenPaint);
    canvas.restore();

    // Subtle floating twinkle star
    final double starAlpha = math.sin(t * math.pi).clamp(0.0, 1.0);
    final Paint starPaint = Paint()
      ..color = const Color(0xFFFDE68A).withValues(alpha: starAlpha * 0.9);
    canvas.drawCircle(Offset(size.width - 10, 6), 1.4, starPaint);
  }

  @override
  bool shouldRepaint(covariant _PillSheenPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
