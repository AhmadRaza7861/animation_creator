import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_localizations.dart';

/// Pro button for the Home header, styled like the header's other buttons
/// (same height and 14 px corners as Settings) in the app's orange brand
/// colours.
///
/// Free users: orange gradient (same as the Home banner and the "ax" of the
/// logo) with a white crown, a soft glow and a light sheen every few seconds.
/// Pro users: calm white button with an orange crown, like Settings, and no
/// animation at all.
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
  static const Color _orangeLight = Color(0xFFFFB038);
  static const Color _orangeDeep = Color(0xFFFF5E28);

  late final AnimationController _loopController;
  late final AnimationController _pressController;
  late final Animation<double> _pressScale;

  @override
  void initState() {
    super.initState();
    _loopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    );
    _syncLoop();

    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 110),
    );
    _pressScale = Tween<double>(begin: 1.0, end: 0.93).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeOut),
    );
  }

  @override
  void didUpdateWidget(covariant AnimatedProButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPro != widget.isPro) _syncLoop();
  }

  /// Animate only while it invites an upgrade; Pro users get a still button.
  void _syncLoop() {
    if (widget.isPro) {
      _loopController.stop();
    } else if (!_loopController.isAnimating) {
      _loopController.repeat();
    }
  }

  @override
  void dispose() {
    _loopController.dispose();
    _pressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String label = context.tr('proBadgeLabel');

    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTapDown: (_) => _pressController.forward(),
        onTapUp: (_) {
          _pressController.reverse();
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        onTapCancel: () => _pressController.reverse(),
        child: ScaleTransition(
          scale: _pressScale,
          child: widget.isPro
              ? _buildActivePill(label)
              : AnimatedBuilder(
                  animation: _loopController,
                  builder: (context, _) => _buildUpgradePill(label),
                ),
        ),
      ),
    );
  }

  /// Pro active: matches the white Settings button, orange crown.
  Widget _buildActivePill(String label) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: ColorConstants.primary.withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ShaderMask(
            shaderCallback: (bounds) => const LinearGradient(
              colors: [_orangeLight, ColorConstants.primary, _orangeDeep],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ).createShader(bounds),
            child: const Icon(
              Icons.workspace_premium_rounded,
              color: Colors.white,
              size: 16,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: ColorConstants.darkText,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }

  /// Upgrade: orange brand gradient with a gentle glow and sheen.
  Widget _buildUpgradePill(String label) {
    final double t = _loopController.value;
    // Smooth 0..1..0 breathing derived from the same loop (no 2nd ticker).
    final double pulse = 0.5 - 0.5 * math.cos(t * 2 * math.pi);

    return Container(
      height: 34,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          colors: [_orangeLight, ColorConstants.primary, _orangeDeep],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: ColorConstants.primary.withValues(alpha: 0.22 + 0.14 * pulse),
            blurRadius: 9 + 3 * pulse,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.scale(
                    scale: 1.0 + 0.07 * pulse,
                    child: const Icon(
                      Icons.workspace_premium_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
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
                ],
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _PillSheenPainter(progress: t)),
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
    // One quick sweep in the first 40% of each loop, then rest.
    if (progress > 0.4) return;
    final double t = progress / 0.4;
    final double x = -size.width * 0.6 + (size.width * 2.2) * t;

    final Rect band =
        Rect.fromLTWH(x, -size.height, size.width * 0.4, size.height * 3);
    final Paint sheenPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: 0.38),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(band);

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(0.35);
    canvas.translate(-size.width / 2, -size.height / 2);
    canvas.drawRect(band, sheenPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PillSheenPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
