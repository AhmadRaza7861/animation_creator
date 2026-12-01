import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'tutorial_project_builder.dart';

/// Vector project generators for the 26 expanded Animation Academy lessons
/// across Animals & Creatures, Expressions & Acting, Stickman & Action,
/// and Creative & Motion.
class ExtraTutorialBuilders {
  ExtraTutorialBuilders._();

  static Map<String, dynamic>? tryBuild(String id) {
    switch (id) {
      // Animals & Creatures
      case 'cat_walk':
        return _buildCatWalkProject();
      case 'hopping_bunny':
        return _buildHoppingBunnyProject();
      case 'swimming_fish':
        return _buildSwimmingFishProject();
      case 'butterfly_flutter':
        return _buildButterflyFlutterProject();
      case 'dog_tail_wag':
        return _buildDogTailWagProject();
      case 'frog_leap':
        return _buildFrogLeapProject();

      // Expressions & Acting
      case 'surprise_take':
        return _buildSurpriseTakeProject();
      case 'laugh_cycle':
        return _buildLaughCycleProject();
      case 'angry_steam':
        return _buildAngrySteamProject();
      case 'sleepy_yawn':
        return _buildSleepyYawnProject();
      case 'heart_eyes_crush':
        return _buildHeartEyesCrushProject();
      case 'head_nod_agree':
        return _buildHeadNodAgreeProject();

      // Stickman & Action
      case 'stickman_punch':
        return _buildStickmanPunchProject();
      case 'stickman_backflip':
        return _buildStickmanBackflipProject();
      case 'soccer_kick':
        return _buildSoccerKickProject();
      case 'anime_power_aura':
        return _buildAnimePowerAuraProject();
      case 'katana_dash':
        return _buildKatanaDashProject();
      case 'skateboard_ollie':
        return _buildSkateboardOllieProject();

      // Creative & Motion
      case 'birthday_cake_loop':
        return _buildBirthdayCakeLoopProject();
      case 'subscribe_bell_cta':
        return _buildSubscribeBellCtaProject();
      case 'kinetic_typography':
        return _buildKineticTypographyProject();
      case 'loading_morph_spinner':
        return _buildLoadingMorphSpinnerProject();
      case 'cozy_rain_window':
        return _buildCozyRainWindowProject();
      case 'rocket_launch_story':
        return _buildRocketLaunchStoryProject();
      case 'flower_bloom_timelapse':
        return _buildFlowerBloomTimelapseProject();
      case 'camera_zoom_storyboard':
        return _buildCameraZoomStoryboardProject();

      // Category 9 additions: Master Practice
      case 'two_character_pass':
        return _buildTwoCharacterPassProject();
      case 'sword_combo_three_hit':
        return _buildSwordComboThreeHitProject();
      case 'drape_cape_wind':
        return _buildDrapeCapeWindProject();
      case 'dynamic_turnaround_360':
        return _buildDynamicTurnaround360Project();
      case 'heavy_monster_stomp':
        return _buildHeavyMonsterStompProject();
      case 'perspective_chase_tunnel':
        return _buildPerspectiveChaseTunnelProject();

      default:
        return null;
    }
  }

  // -------------------------------------------------------------------------
  // Shared drawing helpers
  // -------------------------------------------------------------------------

  static Map<String, dynamic> _ground([double y = 165.0]) =>
      TutorialProjectBuilder.buildStraightLineContent(
        p1: Offset(28, y),
        p2: Offset(332, y),
        color: const Color(0xFF94A3B8),
        strokeWidth: 2.2,
      );

  static void _addBurstRays(
    List<Map<String, dynamic>> out,
    Offset c,
    double r1,
    double r2,
    int count,
    Color color, {
    double strokeWidth = 2.5,
    double angleOffset = 0.0,
  }) {
    for (int k = 0; k < count; k++) {
      final double a = angleOffset + (2 * math.pi * k / count);
      out.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: Offset(c.dx + r1 * math.cos(a), c.dy + r1 * math.sin(a)),
        p2: Offset(c.dx + r2 * math.cos(a), c.dy + r2 * math.sin(a)),
        color: color,
        strokeWidth: strokeWidth,
      ));
    }
  }

  static List<Offset> _heartOutline(Offset c, double size) {
    final List<Offset> pts = <Offset>[];
    const int n = 20;
    for (int k = 0; k <= n; k++) {
      final double t = 2 * math.pi * k / n;
      final double x = 16 * math.pow(math.sin(t), 3).toDouble();
      final double y = -(13 * math.cos(t) -
          5 * math.cos(2 * t) -
          2 * math.cos(3 * t) -
          math.cos(4 * t));
      pts.add(Offset(c.dx + x * (size / 16.0), c.dy + y * (size / 16.0)));
    }
    return pts;
  }

  static void _drawStickPose(
    List<Map<String, dynamic>> out, {
    required Offset hip,
    required Offset shoulder,
    required Offset head,
    double headRadius = 11.5,
    required Offset frontElbow,
    required Offset frontHand,
    required Offset backElbow,
    required Offset backHand,
    required Offset frontKnee,
    required Offset frontFoot,
    required Offset backKnee,
    required Offset backFoot,
    Color bodyColor = const Color(0xFF0F172A),
    Color accentColor = const Color(0xFFEA580C),
    Color backLimbColor = const Color(0xFF64748B),
    double strokeWidth = 3.8,
  }) {
    out.add(TutorialProjectBuilder.buildSmoothLineContent(
      points: [shoulder, backElbow, backHand],
      color: backLimbColor,
      strokeWidth: strokeWidth * 0.85,
    ));
    out.add(TutorialProjectBuilder.buildSmoothLineContent(
      points: [hip, backKnee, backFoot],
      color: backLimbColor,
      strokeWidth: strokeWidth * 0.9,
    ));
    out.add(TutorialProjectBuilder.buildStraightLineContent(
      p1: hip,
      p2: shoulder,
      color: bodyColor,
      strokeWidth: strokeWidth * 1.15,
    ));
    out.add(TutorialProjectBuilder.buildCircleContent(
      center: head,
      radius: headRadius,
      color: bodyColor,
      strokeWidth: strokeWidth * 0.9,
    ));
    out.add(TutorialProjectBuilder.buildSmoothLineContent(
      points: [hip, frontKnee, frontFoot],
      color: accentColor,
      strokeWidth: strokeWidth,
    ));
    out.add(TutorialProjectBuilder.buildSmoothLineContent(
      points: [shoulder, frontElbow, frontHand],
      color: accentColor,
      strokeWidth: strokeWidth * 0.9,
    ));
  }

  // =========================================================================
  // 4. ANIMALS & CREATURES
  // =========================================================================

  static Map<String, dynamic> _buildCatWalkProject() {
    const int frameCount = 16;
    const double floorY = 162.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [_ground(floorY)];
      final List<Map<String, dynamic>> anim = [];

      final double t = 2 * math.pi * i / frameCount;
      final double chestBob = math.sin(2 * t) * 3.5;
      final double hipBob = math.sin(2 * t - 0.8) * 3.5;
      final Offset hip = Offset(132, 114 + hipBob);
      final Offset shoulder = Offset(214, 112 + chestBob);
      final Offset head = Offset(240, 88 + chestBob * 0.7);

      // Motion wave spine guide
      guide.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: Offset(108, 113),
        p2: Offset(248, 113),
        color: const Color(0xFFBAE6FD),
        strokeWidth: 1.5,
      ));

      // Cat spine & torso
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          hip,
          Offset(173, 116 + (chestBob + hipBob) * 0.5),
          shoulder,
          Offset(229, 98 + chestBob),
        ],
        color: const Color(0xFF1E293B),
        strokeWidth: 6.5,
      ));

      // Head + triangular ears
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: head,
        radius: 14,
        color: const Color(0xFF1E293B),
        strokeWidth: 3.5,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(head.dx - 9, head.dy - 9),
          Offset(head.dx - 11, head.dy - 22),
          Offset(head.dx - 1, head.dy - 12),
        ],
        color: const Color(0xFF1E293B),
        strokeWidth: 3.0,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(head.dx + 2, head.dy - 12),
          Offset(head.dx + 11, head.dy - 21),
          Offset(head.dx + 11, head.dy - 8),
        ],
        color: const Color(0xFF1E293B),
        strokeWidth: 3.0,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(head.dx + 6, head.dy - 2),
        radius: 2.2,
        color: const Color(0xFFF59E0B),
        style: PaintingStyle.fill,
      ));

      // Sinuous tail with lag wave
      final double tailWave1 = math.sin(t - 0.6) * 16;
      final double tailWave2 = math.sin(t - 1.5) * 22;
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          hip,
          Offset(hip.dx - 18, hip.dy - 18 + tailWave1 * 0.4),
          Offset(hip.dx - 32, hip.dy - 36 + tailWave2 * 0.5),
          Offset(hip.dx - 22 + tailWave2 * 0.4, hip.dy - 54),
        ],
        color: const Color(0xFFEA580C),
        strokeWidth: 4.0,
      ));

      // 4-beat quadruped leg gait: FL=0, BR=pi/2, FR=pi, BL=3pi/2
      final List<({Offset root, double phase, Color color, double w})> legs = [
        (root: hip, phase: t + 1.5 * math.pi, color: const Color(0xFF64748B), w: 3.5),
        (root: shoulder, phase: t + math.pi, color: const Color(0xFF64748B), w: 3.5),
        (root: hip, phase: t + 0.5 * math.pi, color: const Color(0xFFEA580C), w: 4.5),
        (root: shoulder, phase: t, color: const Color(0xFFEA580C), w: 4.5),
      ];
      for (final leg in legs) {
        final double pawX = leg.root.dx + 22 * math.sin(leg.phase);
        final double lift = math.cos(leg.phase) > 0 ? math.cos(leg.phase) * 16 : 0.0;
        final Offset paw = Offset(pawX, floorY - lift);
        final Offset knee = Offset(
          (leg.root.dx + paw.dx) / 2 + (leg.root == shoulder ? -5 : 6),
          (leg.root.dy + paw.dy) / 2,
        );
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [leg.root, knee, paw, Offset(paw.dx + 6, paw.dy)],
          color: leg.color,
          strokeWidth: leg.w,
        ));
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Cat Stalk & Walk',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildHoppingBunnyProject() {
    const int frameCount = 16;
    const double floorY = 164.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [_ground(floorY)];
      final List<Map<String, dynamic>> anim = [];

      // Parabolic jump arc guide
      final List<Offset> arcPts = [];
      for (int s = 0; s <= 12; s++) {
        final double u = s / 12.0;
        arcPts.add(Offset(110 + 140 * u, 145 - 88 * 4 * u * (1 - u)));
      }
      guide.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: arcPts,
        color: const Color(0xFF7DD3FC),
        strokeWidth: 1.6,
      ));

      double bx;
      double by;
      double rx = 18;
      double ry = 16;
      double earLagY = -12;
      double earLagX = -6;

      if (i <= 2) {
        // Crouch anticipation
        final double f = i / 2.0;
        bx = 120 + f * 6;
        rx = 21 + f * 3;
        ry = 13 - f * 2;
        by = floorY - ry;
        earLagX = -10;
        earLagY = -8;
      } else if (i <= 11) {
        // Airborne hop (f3..11)
        final double u = (i - 2) / 10.0;
        bx = 126 + 120 * u;
        by = (floorY - 18) - 86 * 4 * u * (1 - u);
        final double velY = -(1 - 2 * u); // positive going up, negative falling
        rx = 16;
        ry = 20;
        earLagX = -12;
        earLagY = velY > 0 ? 12 : -18;
      } else if (i <= 13) {
        // Squash landing
        bx = 248;
        rx = 24;
        ry = 11;
        by = floorY - ry;
        earLagX = 8;
        earLagY = -4;
      } else {
        // Settle
        final double u = (i - 13) / 2.0;
        bx = 248 + u * 6;
        rx = 19;
        ry = 16;
        by = floorY - ry;
        earLagX = -4;
        earLagY = -14;
      }

      final Offset body = Offset(bx, by);
      final Offset head = Offset(bx + 14, by - ry * 0.65);

      // Puff tail
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(bx - rx * 0.85, by + 2),
        radius: 6,
        color: const Color(0xFF94A3B8),
        strokeWidth: 2.5,
      ));
      // Bunny body
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: body,
        radius: ry,
        isEllipse: true,
        rx: rx,
        ry: ry,
        color: const Color(0xFF1E293B),
        strokeWidth: 3.5,
      ));
      // Head
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: head,
        radius: 11.5,
        color: const Color(0xFF1E293B),
        strokeWidth: 3.5,
      ));
      // Eye
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(head.dx + 5, head.dy - 2),
        radius: 2.0,
        color: const Color(0xFF1E293B),
        style: PaintingStyle.fill,
      ));
      // Twin floppy ears trailing motion
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(head.dx - 3, head.dy - 9),
          Offset(head.dx - 7 + earLagX * 0.4, head.dy - 22 + earLagY * 0.4),
          Offset(head.dx - 11 + earLagX, head.dy - 30 + earLagY),
        ],
        color: const Color(0xFFF43F5E),
        strokeWidth: 3.5,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(head.dx + 1, head.dy - 10),
          Offset(head.dx - 2 + earLagX * 0.35, head.dy - 23 + earLagY * 0.4),
          Offset(head.dx - 5 + earLagX * 0.9, head.dy - 31 + earLagY),
        ],
        color: const Color(0xFF1E293B),
        strokeWidth: 3.0,
      ));

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Hopping Bunny',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildSwimmingFishProject() {
    const int frameCount = 16;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [];
      final List<Map<String, dynamic>> anim = [];

      final double phase = 2 * math.pi * i / frameCount;
      // Subtle water ripple ring
      guide.add(TutorialProjectBuilder.buildCircleContent(
        center: const Offset(180, 102),
        radius: 82,
        isEllipse: true,
        rx: 125,
        ry: 65,
        color: const Color(0xFFE0F2FE),
        strokeWidth: 1.5,
      ));

      // Build undulating koi spine from nose (x=250) to tail (x=88)
      const int segs = 7;
      final List<Offset> spine = [];
      final List<Offset> upperBody = [];
      final List<Offset> lowerBody = [];
      const List<double> halfWidths = [4.0, 17.0, 22.0, 18.0, 12.0, 6.0, 3.0];

      for (int s = 0; s < segs; s++) {
        final double x = 248.0 - s * 22.0;
        final double amp = 2.0 + s * 3.8;
        final double y = 102.0 + amp * math.sin(phase - s * 0.72);
        spine.add(Offset(x, y));
        upperBody.add(Offset(x, y - halfWidths[s]));
        lowerBody.add(Offset(x, y + halfWidths[s]));
      }

      guide.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: spine,
        color: const Color(0xFF7DD3FC),
        strokeWidth: 1.5,
      ));

      // Closed koi body contour
      final List<Offset> bodyContour = [
        Offset(spine.first.dx + 10, spine.first.dy),
        ...upperBody,
        ...lowerBody.reversed,
        Offset(spine.first.dx + 10, spine.first.dy),
      ];
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: bodyContour,
        color: const Color(0xFFEA580C),
        strokeWidth: 4.0,
      ));

      // Forked tail fin trailing tail tip
      final Offset tailBase = spine.last;
      final double finWhip = math.sin(phase - 4.8) * 18.0;
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(tailBase.dx - 26, tailBase.dy - 22 + finWhip),
          tailBase,
          Offset(tailBase.dx - 26, tailBase.dy + 22 + finWhip),
        ],
        color: const Color(0xFFF97316),
        strokeWidth: 4.0,
      ));

      // Side pectoral fins
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(upperBody[1].dx, upperBody[1].dy),
          Offset(upperBody[1].dx - 16, upperBody[1].dy - 14),
          Offset(upperBody[2].dx - 8, upperBody[2].dy - 2),
        ],
        color: const Color(0xFFFB923C),
        strokeWidth: 3.0,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(lowerBody[1].dx, lowerBody[1].dy),
          Offset(lowerBody[1].dx - 16, lowerBody[1].dy + 14),
          Offset(lowerBody[2].dx - 8, lowerBody[2].dy + 2),
        ],
        color: const Color(0xFFFB923C),
        strokeWidth: 3.0,
      ));

      // Eyes & spot
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(spine[0].dx - 2, spine[0].dy - 7),
        radius: 2.3,
        color: const Color(0xFF0F172A),
        style: PaintingStyle.fill,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(spine[0].dx - 2, spine[0].dy + 7),
        radius: 2.3,
        color: const Color(0xFF0F172A),
        style: PaintingStyle.fill,
      ));

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Swimming Koi Fish',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildButterflyFlutterProject() {
    const int frameCount = 16;
    final List<Map<String, dynamic>> canvases = [];

    final List<Offset> fig8 = [];
    for (int s = 0; s <= 40; s++) {
      final double t = 2 * math.pi * s / 40;
      fig8.add(Offset(180 + 78 * math.sin(t), 102 + 28 * math.sin(2 * t)));
    }

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        TutorialProjectBuilder.buildSmoothLineContent(
          points: fig8,
          color: const Color(0xFFBAE6FD),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      final double t = 2 * math.pi * i / frameCount;
      final Offset c = Offset(180 + 78 * math.sin(t), 102 + 28 * math.sin(2 * t));
      final double flap = (0.35 + 0.65 * math.cos(8 * math.pi * i / frameCount).abs());

      // Body + antennae
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: Offset(c.dx, c.dy - 14),
        p2: Offset(c.dx, c.dy + 15),
        color: const Color(0xFF1E293B),
        strokeWidth: 4.5,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [Offset(c.dx - 1, c.dy - 14), Offset(c.dx - 7, c.dy - 24)],
        color: const Color(0xFF1E293B),
        strokeWidth: 1.8,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [Offset(c.dx + 1, c.dy - 14), Offset(c.dx + 7, c.dy - 24)],
        color: const Color(0xFF1E293B),
        strokeWidth: 1.8,
      ));

      // Symmetric flapping wings
      for (final double dir in [-1.0, 1.0]) {
        final double w = 36.0 * flap;
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            Offset(c.dx, c.dy - 4),
            Offset(c.dx + dir * w * 0.75, c.dy - 28 * (1.2 - 0.35 * flap)),
            Offset(c.dx + dir * w, c.dy - 8),
            Offset(c.dx + dir * w * 0.65, c.dy + 4),
            Offset(c.dx, c.dy + 2),
          ],
          color: const Color(0xFFF59E0B),
          strokeWidth: 3.5,
        ));
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            Offset(c.dx, c.dy + 4),
            Offset(c.dx + dir * w * 0.72, c.dy + 14),
            Offset(c.dx + dir * w * 0.55, c.dy + 28),
            Offset(c.dx, c.dy + 12),
          ],
          color: const Color(0xFFEC4899),
          strokeWidth: 3.0,
        ));
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Butterfly Flight',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildDogTailWagProject() {
    const int frameCount = 12;
    const double floorY = 166.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [_ground(floorY)];
      final List<Map<String, dynamic>> anim = [];

      final double phase = 2 * math.pi * i / frameCount;
      final double tailAngle = math.sin(phase) * 0.7;
      final double headTilt = math.sin(phase) * 4.0;
      const Offset hip = Offset(146, 146);

      // Tail arc guide
      final List<Offset> arcPts = [];
      for (double a = -0.8; a <= 0.85; a += 0.1) {
        arcPts.add(Offset(hip.dx - 26 - 38 * math.cos(a), hip.dy - 24 + 38 * math.sin(a)));
      }
      guide.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: arcPts,
        color: const Color(0xFFBAE6FD),
        strokeWidth: 1.5,
      ));

      // Seated puppy body
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: const Offset(166, 134),
        radius: 26,
        isEllipse: true,
        rx: 26,
        ry: 28,
        color: const Color(0xFF92400E),
        strokeWidth: 3.5,
      ));
      // Front paws
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: const Offset(184, 136),
        p2: const Offset(188, floorY - 2),
        color: const Color(0xFF92400E),
        strokeWidth: 4.0,
      ));
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: const Offset(198, 136),
        p2: const Offset(202, floorY - 2),
        color: const Color(0xFF92400E),
        strokeWidth: 4.0,
      ));

      // Head + happy bounce + floppy ears
      final Offset head = Offset(198 + headTilt * 0.5, 84 - headTilt.abs() * 0.4);
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: head,
        radius: 21,
        color: const Color(0xFF92400E),
        strokeWidth: 3.5,
      ));
      // Floppy ears
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(head.dx - 16, head.dy - 8),
          Offset(head.dx - 27, head.dy + 6 - headTilt * 0.6),
          Offset(head.dx - 21, head.dy + 16),
        ],
        color: const Color(0xFF78350F),
        strokeWidth: 4.0,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(head.dx + 15, head.dy - 8),
          Offset(head.dx + 25, head.dy + 6 + headTilt * 0.6),
          Offset(head.dx + 19, head.dy + 16),
        ],
        color: const Color(0xFF78350F),
        strokeWidth: 4.0,
      ));
      // Collar + eyes + tongue
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: Offset(head.dx - 11, head.dy + 20),
        p2: Offset(head.dx + 11, head.dy + 20),
        color: const Color(0xFFEF4444),
        strokeWidth: 4.0,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(head.dx + 6, head.dy - 4),
        radius: 2.5,
        color: const Color(0xFF0F172A),
        style: PaintingStyle.fill,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(head.dx + 17, head.dy + 2),
        radius: 3.2,
        color: const Color(0xFF0F172A),
        style: PaintingStyle.fill,
      ));

      // Whipping tail
      final Offset tailMid = Offset(
        hip.dx - 18,
        hip.dy - 14 + 14 * math.sin(tailAngle),
      );
      final Offset tailTip = Offset(
        hip.dx - 26 - 38 * math.cos(tailAngle),
        hip.dy - 24 + 38 * math.sin(tailAngle),
      );
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [Offset(hip.dx - 4, hip.dy), tailMid, tailTip],
        color: const Color(0xFFF59E0B),
        strokeWidth: 4.5,
      ));

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Happy Puppy Wag',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildFrogLeapProject() {
    const int frameCount = 18;
    const double padY = 160.0;
    final List<Map<String, dynamic>> canvases = [];

    final List<Offset> leapArc = [];
    for (int s = 0; s <= 14; s++) {
      final double u = s / 14.0;
      leapArc.add(Offset(86 + 188 * u, 146 - 92 * 4 * u * (1 - u)));
    }

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        TutorialProjectBuilder.buildSmoothLineContent(
          points: leapArc,
          color: const Color(0xFFBAE6FD),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      // Left & Right Lily Pads
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: const Offset(86, padY),
        radius: 34,
        isEllipse: true,
        rx: 34,
        ry: 9,
        color: const Color(0xFF22C55E),
        strokeWidth: 3.0,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: const Offset(274, padY),
        radius: 34,
        isEllipse: true,
        rx: 34,
        ry: 9,
        color: const Color(0xFF22C55E),
        strokeWidth: 3.0,
      ));

      Offset frogPos;
      double legExtend = 0.0;
      double squashY = 1.0;

      if (i <= 3) {
        frogPos = Offset(86, padY - 10 + i * 1.2);
        squashY = 0.72;
      } else if (i <= 13) {
        final double u = (i - 3) / 11.0;
        frogPos = Offset(86 + 188 * u, 146 - 92 * 4 * u * (1 - u));
        legExtend = u < 0.45 ? 1.0 : 0.35;
        squashY = 1.15;
      } else {
        final double u = (i - 14) / 3.0;
        frogPos = Offset(274, padY - 10 - u * 4);
        squashY = 0.75 + u * 0.25;
        // Landing water ripples
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: const Offset(274, padY + 4),
          radius: 40 + u * 16,
          isEllipse: true,
          rx: 40 + u * 16,
          ry: 11 + u * 4,
          color: const Color(0xFF38BDF8),
          strokeWidth: 2.0,
        ));
      }

      // Frog body + bulging eyes + hind legs
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: frogPos,
        radius: 14,
        isEllipse: true,
        rx: 17 / squashY,
        ry: 12 * squashY,
        color: const Color(0xFF15803D),
        strokeWidth: 3.5,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(frogPos.dx + 10, frogPos.dy - 11 * squashY),
        radius: 5,
        color: const Color(0xFF15803D),
        strokeWidth: 2.5,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(frogPos.dx - 10, frogPos.dy + 4),
          Offset(frogPos.dx - 22 - 14 * legExtend, frogPos.dy + 12 + 10 * legExtend),
          Offset(frogPos.dx - 12 - 22 * legExtend, frogPos.dy + 16 + 14 * legExtend),
        ],
        color: const Color(0xFF16A34A),
        strokeWidth: 3.5,
      ));

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Frog Pond Leap',
      fps: 12,
      canvases: canvases,
    );
  }

  // =========================================================================
  // 5. EXPRESSIONS & ACTING
  // =========================================================================

  static Map<String, dynamic> _buildSurpriseTakeProject() {
    const int frameCount = 16;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        TutorialProjectBuilder.buildCircleContent(
          center: const Offset(180, 108),
          radius: 48,
          color: const Color(0xFFE2E8F0),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      double rx = 46;
      double ry = 46;
      double dy = 0;
      double eyeR = 6.5;
      double browLift = 0;
      double jawDrop = 3;

      if (i <= 2) {
        // Calm neutral
      } else if (i == 3) {
        // Anticipation squash & blink
        rx = 52;
        ry = 38;
        dy = 8;
        eyeR = 2;
      } else if (i <= 8) {
        // Explosive pop-out double take!
        final double jitter = i.isEven ? -2.0 : 2.0;
        rx = 39;
        ry = 58;
        dy = -10 + jitter * 0.5;
        eyeR = 13.5;
        browLift = 22;
        jawDrop = 20;
        _addBurstRays(anim, Offset(180, 96), 62, 78, 8, const Color(0xFFF59E0B), strokeWidth: 2.5);
      } else {
        // Settle into wide-eyed stare
        final double t = (i - 9) / 6.0;
        rx = 42 + 4 * t;
        ry = 52 - 6 * t;
        dy = -4 * (1 - t);
        eyeR = 11 - 2 * t;
        browLift = 14 - 6 * t;
        jawDrop = 10 - 5 * t;
      }

      final Offset c = Offset(180, 108 + dy);
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: c,
        radius: 46,
        isEllipse: true,
        rx: rx,
        ry: ry,
        color: const Color(0xFF1E293B),
        strokeWidth: 4.0,
      ));

      // Eyes & pupils
      for (final double side in [-18.0, 18.0]) {
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: Offset(c.dx + side, c.dy - 8),
          radius: eyeR,
          color: const Color(0xFF1E293B),
          strokeWidth: 3.0,
        ));
        if (eyeR > 4) {
          anim.add(TutorialProjectBuilder.buildCircleContent(
            center: Offset(c.dx + side, c.dy - 8),
            radius: 2.5,
            color: const Color(0xFF0F172A),
            style: PaintingStyle.fill,
          ));
        }
        // Eyebrows
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            Offset(c.dx + side - 10, c.dy - 20 - browLift),
            Offset(c.dx + side, c.dy - 25 - browLift),
            Offset(c.dx + side + 10, c.dy - 20 - browLift),
          ],
          color: const Color(0xFF0F172A),
          strokeWidth: 3.2,
        ));
      }

      // Mouth
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(c.dx, c.dy + 20),
        radius: jawDrop,
        isEllipse: true,
        rx: 11,
        ry: jawDrop,
        color: const Color(0xFFEF4444),
        strokeWidth: 3.2,
      ));

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Classic Double Take',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildLaughCycleProject() {
    const int frameCount = 14;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        TutorialProjectBuilder.buildStraightLineContent(
          p1: const Offset(180, 35),
          p2: const Offset(180, 175),
          color: const Color(0xFFE2E8F0),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      final double heave = math.sin(4 * math.pi * i / frameCount);
      final Offset head = Offset(180, 95 + heave * 7.0);

      // Bouncing shoulders
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(118, 172 - heave * 4),
          Offset(145, 146 - heave * 6),
          Offset(215, 146 - heave * 6),
          Offset(242, 172 - heave * 4),
        ],
        color: const Color(0xFF3B82F6),
        strokeWidth: 4.5,
      ));

      // Head
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: head,
        radius: 42,
        isEllipse: true,
        rx: 43 + heave * 2,
        ry: 40 - heave * 2,
        color: const Color(0xFF1E293B),
        strokeWidth: 4.0,
      ));

      // Happy upturned eyes ^ ^
      for (final double side in [-16.0, 16.0]) {
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            Offset(head.dx + side - 8, head.dy - 6),
            Offset(head.dx + side, head.dy - 14),
            Offset(head.dx + side + 8, head.dy - 6),
          ],
          color: const Color(0xFF0F172A),
          strokeWidth: 3.5,
        ));
      }

      // Big laughing D-mouth expanding with bounce
      final double mouthOpen = 12 + (heave + 1) * 5;
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(head.dx - 20, head.dy + 6),
          Offset(head.dx, head.dy + 8),
          Offset(head.dx + 20, head.dy + 6),
          Offset(head.dx + 14, head.dy + 6 + mouthOpen),
          Offset(head.dx - 14, head.dy + 6 + mouthOpen),
          Offset(head.dx - 20, head.dy + 6),
        ],
        color: const Color(0xFFEF4444),
        strokeWidth: 3.5,
      ));

      // Joy lines
      if (heave > 0.2) {
        _addBurstRays(anim, Offset(head.dx, head.dy - 12), 54, 66, 6, const Color(0xFFF59E0B), strokeWidth: 2.2);
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Belly Laugh Loop',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildAngrySteamProject() {
    const int frameCount = 16;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        TutorialProjectBuilder.buildStraightLineContent(
          p1: const Offset(102, 100),
          p2: const Offset(70, 32),
          color: const Color(0xFFFECACA),
          strokeWidth: 1.5,
        ),
        TutorialProjectBuilder.buildStraightLineContent(
          p1: const Offset(258, 100),
          p2: const Offset(290, 32),
          color: const Color(0xFFFECACA),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      // Fast vibration head tremor
      final double tremor = i.isEven ? -2.8 : 2.8;
      final Offset head = Offset(180 + tremor, 114);

      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: head,
        radius: 44,
        color: const Color(0xFFDC2626),
        strokeWidth: 4.0,
      ));

      // Deep V furrowed brows + intense narrowed eyes
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [Offset(head.dx - 26, head.dy - 18), Offset(head.dx - 6, head.dy - 6)],
        color: const Color(0xFF0F172A),
        strokeWidth: 4.2,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [Offset(head.dx + 26, head.dy - 18), Offset(head.dx + 6, head.dy - 6)],
        color: const Color(0xFF0F172A),
        strokeWidth: 4.2,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(head.dx - 15, head.dy - 3),
        radius: 3.5,
        color: const Color(0xFF0F172A),
        style: PaintingStyle.fill,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(head.dx + 15, head.dy - 3),
        radius: 3.5,
        color: const Color(0xFF0F172A),
        style: PaintingStyle.fill,
      ));

      // Clenched zig-zag teeth mouth
      anim.add(TutorialProjectBuilder.buildRectangleContent(
        p1: Offset(head.dx - 18, head.dy + 12),
        p2: Offset(head.dx + 18, head.dy + 24),
        color: const Color(0xFF0F172A),
        strokeWidth: 3.0,
      ));
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: Offset(head.dx - 18, head.dy + 18),
        p2: Offset(head.dx + 18, head.dy + 18),
        color: const Color(0xFF0F172A),
        strokeWidth: 2.0,
      ));

      // Twin rising ear steam puffs cycling in 2 staggered waves
      for (int puff = 0; puff < 2; puff++) {
        final double u = ((i + puff * 8) % frameCount) / frameCount;
        final double r = 7 + u * 13;
        final double y = 96 - u * 64;
        final double spreadX = 56 + u * 34;
        final Color puffCol = u > 0.7 ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: Offset(180 - spreadX, y),
          radius: r,
          color: puffCol,
          strokeWidth: 2.8,
        ));
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: Offset(180 + spreadX, y),
          radius: r,
          color: puffCol,
          strokeWidth: 2.8,
        ));
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Comic Rage & Steam',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildSleepyYawnProject() {
    const int frameCount = 18;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        TutorialProjectBuilder.buildCircleContent(
          center: const Offset(180, 112),
          radius: 44,
          color: const Color(0xFFE2E8F0),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      double yawnOpen = 0.0;
      double stretchX = 0.0;
      double nodY = 0.0;

      if (i <= 3) {
        nodY = i * 1.5;
      } else if (i <= 11) {
        final double u = math.sin(math.pi * (i - 3) / 9.0);
        yawnOpen = 18 * u;
        stretchX = 4 * u;
        nodY = -6 * u;
      } else {
        nodY = (i - 11) * 1.2;
      }

      final Offset c = Offset(180, 112 + nodY);
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: c,
        radius: 44,
        isEllipse: true,
        rx: 44 - stretchX * 0.7,
        ry: 44 + stretchX,
        color: const Color(0xFF334155),
        strokeWidth: 3.8,
      ));

      // Droopy closed crescent eyelids
      for (final double side in [-15.0, 15.0]) {
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            Offset(c.dx + side - 8, c.dy - 8),
            Offset(c.dx + side, c.dy - 4),
            Offset(c.dx + side + 8, c.dy - 8),
          ],
          color: const Color(0xFF334155),
          strokeWidth: 3.0,
        ));
      }

      // Yawning mouth
      if (yawnOpen > 3.0) {
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: Offset(c.dx, c.dy + 16),
          radius: yawnOpen,
          isEllipse: true,
          rx: 12,
          ry: yawnOpen,
          color: const Color(0xFFEC4899),
          strokeWidth: 3.2,
        ));
      } else {
        anim.add(TutorialProjectBuilder.buildStraightLineContent(
          p1: Offset(c.dx - 7, c.dy + 16),
          p2: Offset(c.dx + 7, c.dy + 16),
          color: const Color(0xFF334155),
          strokeWidth: 3.0,
        ));
      }

      // Floating "Z" after yawn (f11..17)
      if (i >= 11) {
        final double u = (i - 11) / 6.0;
        final Offset zPos = Offset(234 + u * 24, 78 - u * 44);
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            Offset(zPos.dx - 7, zPos.dy - 7),
            Offset(zPos.dx + 7, zPos.dy - 7),
            Offset(zPos.dx - 7, zPos.dy + 7),
            Offset(zPos.dx + 7, zPos.dy + 7),
          ],
          color: const Color(0xFF6366F1),
          strokeWidth: 2.8,
        ));
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Sleepy Yawn & Stretch',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildHeartEyesCrushProject() {
    const int frameCount = 14;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        TutorialProjectBuilder.buildCircleContent(
          center: const Offset(180, 112),
          radius: 44,
          color: const Color(0xFFFCE7F3),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      final double bounce = i <= 2
          ? 5.0 * (i / 2.0)
          : -6.0 * math.sin(math.pi * (i - 2) / 11.0);
      final Offset c = Offset(180, 114 + bounce);

      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: c,
        radius: 44,
        isEllipse: true,
        rx: 44 + (bounce > 0 ? 4 : -2),
        ry: 44 - (bounce > 0 ? 4 : -2),
        color: const Color(0xFF1E293B),
        strokeWidth: 3.8,
      ));

      final double heartScale = i <= 2 ? 4.0 : (i <= 5 ? 14.0 : 11.5);
      for (final double side in [-17.0, 17.0]) {
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: _heartOutline(Offset(c.dx + side, c.dy - 8), heartScale),
          color: const Color(0xFFEC4899),
          strokeWidth: 3.2,
        ));
      }

      // Smile
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(c.dx - 14, c.dy + 13),
          Offset(c.dx, c.dy + 22),
          Offset(c.dx + 14, c.dy + 13),
        ],
        color: const Color(0xFF1E293B),
        strokeWidth: 3.2,
      ));

      // Floating mini hearts
      if (i >= 3) {
        final double u = (i - 3) / 10.0;
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: _heartOutline(Offset(118 - u * 10, 74 - u * 36), 8.0),
          color: const Color(0xFFF43F5E),
          strokeWidth: 2.5,
        ));
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: _heartOutline(Offset(244 + u * 12, 82 - u * 42), 9.0),
          color: const Color(0xFFEC4899),
          strokeWidth: 2.5,
        ));
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Love & Heart Eyes',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildHeadNodAgreeProject() {
    const int frameCount = 14;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        TutorialProjectBuilder.buildCircleContent(
          center: const Offset(180, 102),
          radius: 44,
          color: const Color(0xFFBAE6FD),
          strokeWidth: 1.5,
        ),
        TutorialProjectBuilder.buildStraightLineContent(
          p1: const Offset(180, 50),
          p2: const Offset(180, 160),
          color: const Color(0xFFCBD5E1),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      // 2 crisp nods over 14 frames with slight anticipation lift
      final double pitch = math.sin(4 * math.pi * i / frameCount);
      final Offset head = Offset(180, 102 + pitch * 8.0);
      final double featureShiftY = pitch * 14.0;

      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: head,
        radius: 44,
        isEllipse: true,
        rx: 44 + (pitch > 0 ? pitch * 3.0 : 0),
        ry: 44 - (pitch > 0 ? pitch * 3.0 : 0),
        color: const Color(0xFF1E293B),
        strokeWidth: 4.0,
      ));

      // Curved 3D face horizontal centerline
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(head.dx - 41, head.dy + featureShiftY * 0.4),
          Offset(head.dx, head.dy + featureShiftY),
          Offset(head.dx + 41, head.dy + featureShiftY * 0.4),
        ],
        color: const Color(0xFF94A3B8),
        strokeWidth: 1.8,
      ));

      for (final double side in [-15.0, 15.0]) {
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: Offset(head.dx + side, head.dy - 4 + featureShiftY),
          radius: 4.0,
          color: const Color(0xFF0F172A),
          style: PaintingStyle.fill,
        ));
      }

      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(head.dx - 13, head.dy + 14 + featureShiftY),
          Offset(head.dx, head.dy + 20 + featureShiftY),
          Offset(head.dx + 13, head.dy + 14 + featureShiftY),
        ],
        color: const Color(0xFF16A34A),
        strokeWidth: 3.2,
      ));

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Emphatic Head Nod',
      fps: 12,
      canvases: canvases,
    );
  }

  // =========================================================================
  // 6. STICKMAN & ACTION
  // =========================================================================

  static Map<String, dynamic> _buildStickmanPunchProject() {
    const int frameCount = 16;
    const double floorY = 166.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        _ground(floorY),
        TutorialProjectBuilder.buildCircleContent(
          center: const Offset(256, 84),
          radius: 14,
          color: const Color(0xFFFDE68A),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      double twist = 0; // <0 coil back, >0 punch extend
      bool isSmear = false;
      bool showImpact = false;

      if (i <= 2) {
        twist = 0.0;
      } else if (i <= 5) {
        twist = -((i - 2) / 3.0); // windup
      } else if (i <= 8) {
        twist = 1.0;
        isSmear = (i == 6 || i == 7);
        showImpact = (i >= 7);
      } else {
        twist = 1.0 - (i - 8) / 7.0;
        showImpact = (i <= 10);
      }

      final Offset hip = Offset(152 + twist * 18, 114);
      final Offset shoulder = Offset(hip.dx + twist * 16, 76);
      final Offset head = Offset(shoulder.dx + twist * 6, 54);
      final Offset hand = Offset(shoulder.dx + 22 + twist * 52, 82);

      _drawStickPose(
        anim,
        hip: hip,
        shoulder: shoulder,
        head: head,
        frontElbow: Offset((shoulder.dx + hand.dx) / 2, shoulder.dy + 10),
        frontHand: hand,
        backElbow: Offset(shoulder.dx - 16, shoulder.dy + 14),
        backHand: Offset(shoulder.dx - 24, shoulder.dy + 4),
        frontKnee: Offset(hip.dx + 22, 138),
        frontFoot: Offset(194, floorY),
        backKnee: Offset(hip.dx - 22, 138),
        backFoot: Offset(112, floorY),
      );

      if (isSmear) {
        for (int s = -1; s <= 1; s++) {
          anim.add(TutorialProjectBuilder.buildStraightLineContent(
            p1: Offset(shoulder.dx + 16, 82 + s * 7.0),
            p2: Offset(hand.dx, 82 + s * 5.0),
            color: const Color(0xFFF59E0B),
            strokeWidth: 3.5,
          ));
        }
      }
      if (showImpact) {
        _addBurstRays(anim, const Offset(256, 84), 8, 28, 7, const Color(0xFFEF4444), strokeWidth: 3.0);
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Power Punch Combo',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildStickmanBackflipProject() {
    const int frameCount = 18;
    const double floorY = 168.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        _ground(floorY),
        TutorialProjectBuilder.buildCircleContent(
          center: const Offset(180, 92),
          radius: 40,
          color: const Color(0xFFE0F2FE),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      double cx = 180;
      double cy = 114;
      double rot = 0.0; // radians counter-clockwise backflip
      double tuck = 1.0; // 1.0 extended, 0.55 tight tuck

      if (i <= 1) {
        cx = 220;
        cy = 116;
      } else if (i <= 4) {
        // Deep crouch anticipation
        final double f = (i - 1) / 3.0;
        cx = 220;
        cy = 116 + 20 * f;
        rot = 0.35 * f;
      } else if (i <= 13) {
        // Airborne backflip arc from x=220 -> x=140
        final double u = (i - 4) / 10.0;
        cx = 220 - 84 * u;
        cy = 122 - 58 * 4 * u * (1 - u);
        rot = -2 * math.pi * u; // full 360 backwards spin
        tuck = (u > 0.15 && u < 0.85) ? 0.58 : 1.0;
      } else {
        // Shock-absorb knee bend landing & recover
        final double f = (i - 14) / 3.0;
        cx = 136;
        cy = 132 - 16 * f;
        rot = 0;
      }

      Offset rotPt(double dx, double dy) {
        final double c = math.cos(rot);
        final double s = math.sin(rot);
        return Offset(cx + dx * c - dy * s, cy + dx * s + dy * c);
      }

      _drawStickPose(
        anim,
        hip: rotPt(0, 0),
        shoulder: rotPt(0, -34 * tuck),
        head: rotPt(0, -52 * tuck),
        headRadius: 10.5,
        frontElbow: rotPt(-12, -20 * tuck),
        frontHand: rotPt(-18, -6 * tuck),
        backElbow: rotPt(12, -20 * tuck),
        backHand: rotPt(16, -6 * tuck),
        frontKnee: rotPt(-10, 22 * tuck),
        frontFoot: rotPt(2, 46 * tuck),
        backKnee: rotPt(8, 22 * tuck),
        backFoot: rotPt(14, 46 * tuck),
      );

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Parkour Backflip',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildSoccerKickProject() {
    const int frameCount = 18;
    const double floorY = 166.0;
    final List<Map<String, dynamic>> canvases = [];

    final List<Offset> ballPath = [];
    for (int s = 0; s <= 12; s++) {
      final double u = s / 12.0;
      ballPath.add(Offset(200 + 125 * u, 118 - 78 * u));
    }

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        _ground(floorY),
        TutorialProjectBuilder.buildSmoothLineContent(
          points: ballPath,
          color: const Color(0xFFBAE6FD),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      // Ball position
      Offset ball;
      if (i <= 9) {
        final double u = i / 9.0;
        ball = Offset(265 - 65 * u, 60 + 58 * u);
      } else {
        final double u = (i - 9) / 8.0;
        ball = Offset(200 + 125 * u, 118 - 78 * u);
      }

      // Kicker tilt + scissor strike around f=9
      double lean = 0.0;
      double kickAngle = 0.0;
      if (i <= 4) {
        lean = -(i / 4.0) * 0.4;
      } else if (i <= 11) {
        final double f = ((i - 4) / 5.0).clamp(0.0, 1.0);
        lean = -0.4 - 0.8 * f;
        kickAngle = 1.65 * f;
      } else {
        final double f = 1.0 - (i - 11) / 6.0;
        lean = -1.2 * f;
        kickAngle = 1.65 * f;
      }

      final Offset hip = Offset(138, 120 + (lean.abs() * 14));
      final Offset shoulder = Offset(hip.dx + 34 * math.sin(lean), hip.dy - 34 * math.cos(lean));
      final Offset head = Offset(shoulder.dx + 16 * math.sin(lean), shoulder.dy - 16 * math.cos(lean));
      final Offset kickFoot = Offset(
        hip.dx + 48 * math.sin(kickAngle),
        hip.dy + 48 * math.cos(kickAngle) * 0.4 - 16 * math.sin(kickAngle),
      );

      _drawStickPose(
        anim,
        hip: hip,
        shoulder: shoulder,
        head: head,
        frontElbow: Offset(shoulder.dx + 12, shoulder.dy + 14),
        frontHand: Offset(shoulder.dx + 22, shoulder.dy + 4),
        backElbow: Offset(shoulder.dx - 16, shoulder.dy + 16),
        backHand: Offset(shoulder.dx - 22, shoulder.dy + 28),
        frontKnee: Offset((hip.dx + kickFoot.dx) / 2, (hip.dy + kickFoot.dy) / 2 - 4),
        frontFoot: kickFoot,
        backKnee: Offset(hip.dx - 10, 144),
        backFoot: Offset(128, floorY),
      );

      // Ball
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: ball,
        radius: 10,
        color: const Color(0xFF0F172A),
        strokeWidth: 3.0,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: ball,
        radius: 3.5,
        color: const Color(0xFF0F172A),
        style: PaintingStyle.fill,
      ));

      if (i == 9 || i == 10) {
        _addBurstRays(anim, const Offset(196, 118), 10, 26, 6, const Color(0xFFF59E0B), strokeWidth: 3.0);
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Flying Soccer Kick',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildAnimePowerAuraProject() {
    const int frameCount = 16;
    const double floorY = 168.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [_ground(floorY)];
      final List<Map<String, dynamic>> anim = [];

      final double phase = 2 * math.pi * i / frameCount;
      final double tremor = i.isEven ? -1.5 : 1.5;

      // Ground shockwave rings
      for (int r = 0; r < 2; r++) {
        final double u = ((i + r * 8) % frameCount) / frameCount;
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: const Offset(180, floorY),
          radius: 30 + u * 85,
          isEllipse: true,
          rx: 30 + u * 85,
          ry: 8 + u * 16,
          color: const Color(0xFF38BDF8),
          strokeWidth: 2.2,
        ));
      }

      // Surging upward anime flame aura spikes
      for (int layer = 0; layer < 2; layer++) {
        final double scale = layer == 0 ? 1.0 : 0.72;
        final Color col = layer == 0 ? const Color(0xFFF59E0B) : const Color(0xFF38BDF8);
        final List<Offset> aura = [];
        for (int k = 0; k <= 10; k++) {
          final double frac = k / 10.0;
          final double ang = math.pi * frac;
          final double spike = (k.isOdd ? 24.0 : 6.0) +
              12.0 * math.sin(phase + k * 1.4 + layer);
          final double rx = (62 + spike) * scale;
          final double ry = (95 + spike * 1.3) * scale;
          aura.add(Offset(
            180 - rx * math.cos(ang),
            floorY - ry * math.sin(ang),
          ));
        }
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: aura,
          color: col,
          strokeWidth: layer == 0 ? 3.5 : 2.5,
        ));
      }

      // Braced power-stance hero
      _drawStickPose(
        anim,
        hip: Offset(180 + tremor, 122),
        shoulder: Offset(180 + tremor, 86),
        head: Offset(180 + tremor, 64),
        frontElbow: Offset(202 + tremor, 98),
        frontHand: Offset(208 + tremor, 114),
        backElbow: Offset(158 + tremor, 98),
        backHand: Offset(152 + tremor, 114),
        frontKnee: Offset(204 + tremor, 144),
        frontFoot: const Offset(212, floorY),
        backKnee: Offset(156 + tremor, 144),
        backFoot: const Offset(148, floorY),
      );

      // Floating rocks rising
      for (int p = 0; p < 3; p++) {
        final double u = ((i + p * 5) % frameCount) / frameCount;
        final double px = 112 + p * 68.0 + (p == 1 ? 30 : -10);
        final double py = 160 - u * 115;
        anim.add(TutorialProjectBuilder.buildRectangleContent(
          p1: Offset(px - 3, py - 3),
          p2: Offset(px + 3, py + 3),
          color: const Color(0xFF475569),
          strokeWidth: 2.0,
        ));
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Anime Power-Up Aura',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildKatanaDashProject() {
    const int frameCount = 16;
    const double floorY = 166.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        _ground(floorY),
        TutorialProjectBuilder.buildStraightLineContent(
          p1: const Offset(55, 130),
          p2: const Offset(300, 130),
          color: const Color(0xFFBAE6FD),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      if (i <= 4) {
        // Low crouch anticipation on left
        final double lean = i * 4.0;
        _drawStickPose(
          anim,
          hip: Offset(78 + lean * 0.2, 138),
          shoulder: Offset(96 + lean * 0.4, 116),
          head: Offset(110 + lean * 0.4, 98),
          frontElbow: const Offset(88, 128),
          frontHand: const Offset(72, 132),
          backElbow: const Offset(104, 124),
          backHand: const Offset(118, 122),
          frontKnee: const Offset(104, 148),
          frontFoot: const Offset(112, floorY),
          backKnee: const Offset(62, 150),
          backFoot: const Offset(48, floorY),
        );
        // Sword gleam at f3..4
        if (i >= 3) {
          _addBurstRays(anim, const Offset(118, 122), 3, 16, 4, const Color(0xFF38BDF8), strokeWidth: 2.5);
        }
      } else if (i <= 9) {
        // High-speed dash streaks & cyan afterimage
        for (int g = 0; g < 3; g++) {
          final double gx = 80 + g * 58.0;
          anim.add(TutorialProjectBuilder.buildStraightLineContent(
            p1: Offset(gx, 124),
            p2: Offset(gx + 68, 116),
            color: const Color(0xFF38BDF8),
            strokeWidth: 4.0,
          ));
        }
        // Slash burst across right half
        if (i >= 7) {
          anim.add(TutorialProjectBuilder.buildSmoothLineContent(
            points: const [
              Offset(175, 148),
              Offset(225, 95),
              Offset(282, 46),
            ],
            color: const Color(0xFFF59E0B),
            strokeWidth: 6.0,
          ));
        }
      } else {
        // Calm end stance on right
        _drawStickPose(
          anim,
          hip: const Offset(276, 118),
          shoulder: const Offset(276, 82),
          head: const Offset(272, 60),
          frontElbow: const Offset(260, 98),
          frontHand: const Offset(248, 108),
          backElbow: const Offset(290, 96),
          backHand: const Offset(300, 106),
          frontKnee: const Offset(262, 142),
          frontFoot: const Offset(256, floorY),
          backKnee: const Offset(290, 142),
          backFoot: const Offset(296, floorY),
        );
        anim.add(TutorialProjectBuilder.buildStraightLineContent(
          p1: const Offset(248, 108),
          p2: const Offset(214, 120),
          color: const Color(0xFF64748B),
          strokeWidth: 2.8,
        ));
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Lightning Dash Step',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildSkateboardOllieProject() {
    const int frameCount = 18;
    const double floorY = 166.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [_ground(floorY)];
      final List<Map<String, dynamic>> anim = [];

      // Center obstacle box
      anim.add(TutorialProjectBuilder.buildRectangleContent(
        p1: const Offset(164, 142),
        p2: const Offset(196, floorY),
        color: const Color(0xFF64748B),
        strokeWidth: 3.0,
      ));

      final double x = 62 + (236.0 * i / (frameCount - 1));
      double boardY = floorY - 6;
      double boardTilt = 0.0;
      double crouch = 0.0;

      if (i <= 3) {
        crouch = i * 4.0;
      } else if (i <= 6) {
        // Tail pop & nose steep rise
        final double u = (i - 3) / 3.0;
        boardY = (floorY - 6) - u * 44;
        boardTilt = -0.58 * u;
        crouch = 12 - u * 8;
      } else if (i <= 11) {
        // Leveled out above box!
        final double u = (i - 6) / 5.0;
        boardY = 112 - 22 * math.sin(math.pi * u);
        boardTilt = -0.25 + 0.4 * u;
        crouch = 8;
      } else {
        // Descent & roll out
        final double u = (i - 11) / 6.0;
        boardY = 112 + (floorY - 6 - 112) * math.min(1.0, u * 1.4);
        boardTilt = (1 - math.min(1.0, u * 1.6)) * 0.25;
        crouch = u < 0.7 ? 10 : 3;
      }

      // Skateboard deck + wheels
      final double cosT = math.cos(boardTilt);
      final double sinT = math.sin(boardTilt);
      final Offset tail = Offset(x - 24 * cosT, boardY - 24 * sinT);
      final Offset nose = Offset(x + 24 * cosT, boardY + 24 * sinT);
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: tail,
        p2: nose,
        color: const Color(0xFF0F172A),
        strokeWidth: 4.5,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(x - 14 * cosT, boardY - 14 * sinT + 4),
        radius: 3.5,
        color: const Color(0xFFEA580C),
        style: PaintingStyle.fill,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(x + 14 * cosT, boardY + 14 * sinT + 4),
        radius: 3.5,
        color: const Color(0xFFEA580C),
        style: PaintingStyle.fill,
      ));

      // Skater sticking to board
      final Offset hip = Offset(x, boardY - 40 + crouch * 0.7);
      final Offset shoulder = Offset(x + 4, hip.dy - 28 + crouch * 0.3);
      _drawStickPose(
        anim,
        hip: hip,
        shoulder: shoulder,
        head: Offset(shoulder.dx + 2, shoulder.dy - 17),
        headRadius: 9.5,
        frontElbow: Offset(shoulder.dx + 18, shoulder.dy + 2),
        frontHand: Offset(shoulder.dx + 26, shoulder.dy - 8),
        backElbow: Offset(shoulder.dx - 18, shoulder.dy + 4),
        backHand: Offset(shoulder.dx - 26, shoulder.dy - 6),
        frontKnee: Offset(x + 14, (hip.dy + nose.dy) / 2),
        frontFoot: Offset(x + 12 * cosT, boardY + 12 * sinT - 2),
        backKnee: Offset(x - 12, (hip.dy + tail.dy) / 2),
        backFoot: Offset(x - 14 * cosT, boardY - 14 * sinT - 2),
        strokeWidth: 3.2,
      );

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Skateboard Ollie',
      fps: 12,
      canvases: canvases,
    );
  }

  // =========================================================================
  // 8. CREATIVE & MOTION
  // =========================================================================

  static Map<String, dynamic> _buildBirthdayCakeLoopProject() {
    const int frameCount = 14;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        TutorialProjectBuilder.buildStraightLineContent(
          p1: const Offset(180, 24),
          p2: const Offset(180, 180),
          color: const Color(0xFFFDE68A),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      final double bob = math.sin(2 * math.pi * i / frameCount) * 3.0;
      // Cake base & top tier
      anim.add(TutorialProjectBuilder.buildRectangleContent(
        p1: Offset(115, 130 + bob),
        p2: Offset(245, 170 + bob),
        color: const Color(0xFFEC4899),
        strokeWidth: 3.5,
      ));
      anim.add(TutorialProjectBuilder.buildRectangleContent(
        p1: Offset(136, 98 + bob),
        p2: Offset(224, 130 + bob),
        color: const Color(0xFFFB7185),
        strokeWidth: 3.5,
      ));
      // Scalloped frosting drip
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(136, 108 + bob),
          Offset(154, 116 + bob),
          Offset(172, 108 + bob),
          Offset(188, 116 + bob),
          Offset(206, 108 + bob),
          Offset(224, 114 + bob),
        ],
        color: const Color(0xFFF43F5E),
        strokeWidth: 2.8,
      ));

      // Candle + flickering flame
      anim.add(TutorialProjectBuilder.buildRectangleContent(
        p1: Offset(175, 68 + bob),
        p2: Offset(185, 98 + bob),
        color: const Color(0xFF3B82F6),
        strokeWidth: 3.0,
      ));
      final double flicker = math.sin(4 * math.pi * i / frameCount) * 3.5;
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(180, 66 + bob),
          Offset(174, 56 + bob),
          Offset(180 + flicker, 40 + bob),
          Offset(186, 56 + bob),
          Offset(180, 66 + bob),
        ],
        color: const Color(0xFFF59E0B),
        strokeWidth: 3.2,
      ));

      // Popping confetti particles cycling upward/outward
      const List<Color> confColors = [
        Color(0xFF3B82F6),
        Color(0xFF22C55E),
        Color(0xFFF59E0B),
        Color(0xFF8B5CF6),
      ];
      for (int c = 0; c < 4; c++) {
        final double u = ((i + c * 3) % frameCount) / frameCount;
        final double side = c.isEven ? -1.0 : 1.0;
        final double cx = 180 + side * (42 + c * 18 + u * 35);
        final double cy = 96 - u * 56 + 18 * u * u;
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: Offset(cx, cy),
          radius: 4.0,
          color: confColors[c],
          style: PaintingStyle.fill,
        ));
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Animated Birthday Card',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildSubscribeBellCtaProject() {
    const int frameCount = 16;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        TutorialProjectBuilder.buildRectangleContent(
          p1: const Offset(62, 54),
          p2: const Offset(298, 148),
          color: const Color(0xFFE2E8F0),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      final double popScale = i >= 4 && i <= 8
          ? 1.0 + 0.16 * math.sin(math.pi * (i - 4) / 4.0)
          : 1.0;
      final double swing = i >= 5 && i <= 12
          ? math.sin((i - 5) * 1.4) * 10.0
          : 0.0;

      // CTA Pill card
      anim.add(TutorialProjectBuilder.buildRectangleContent(
        p1: Offset(74 - (popScale - 1) * 18, 64 - (popScale - 1) * 10),
        p2: Offset(286 + (popScale - 1) * 18, 138 + (popScale - 1) * 10),
        color: i >= 5 ? const Color(0xFFEF4444) : const Color(0xFF1E293B),
        strokeWidth: 4.0,
      ));

      // Ringing Bell inside card
      final Offset bellCenter = Offset(145, 98);
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(bellCenter.dx - 18 + swing * 0.4, bellCenter.dy + 14),
          Offset(bellCenter.dx - 13 + swing * 0.5, bellCenter.dy - 8),
          Offset(bellCenter.dx + swing * 0.6, bellCenter.dy - 18),
          Offset(bellCenter.dx + 13 + swing * 0.5, bellCenter.dy - 8),
          Offset(bellCenter.dx + 18 + swing * 0.4, bellCenter.dy + 14),
          Offset(bellCenter.dx - 18 + swing * 0.4, bellCenter.dy + 14),
        ],
        color: const Color(0xFFF59E0B),
        strokeWidth: 3.5,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(bellCenter.dx - swing * 0.5, bellCenter.dy + 18),
        radius: 4.0,
        color: const Color(0xFFF59E0B),
        style: PaintingStyle.fill,
      ));

      // Thumbs-up / Action indicator on right half
      anim.add(TutorialProjectBuilder.buildRectangleContent(
        p1: Offset(205, 94 - (popScale - 1) * 18),
        p2: Offset(234, 118 - (popScale - 1) * 18),
        color: const Color(0xFF3B82F6),
        strokeWidth: 3.5,
      ));
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: Offset(214, 94 - (popScale - 1) * 18),
        p2: Offset(219, 78 - (popScale - 1) * 18),
        color: const Color(0xFF3B82F6),
        strokeWidth: 4.0,
      ));

      if (i >= 5 && i <= 9) {
        _addBurstRays(anim, bellCenter, 26, 38, 6, const Color(0xFFF59E0B), strokeWidth: 2.5);
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Like & Bell Social CTA',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildKineticTypographyProject() {
    const int frameCount = 16;
    const double baseY = 128.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        _ground(baseY),
        TutorialProjectBuilder.buildStraightLineContent(
          p1: const Offset(48, 64),
          p2: const Offset(312, 64),
          color: const Color(0xFFE2E8F0),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      double letterOffset(int delay) {
        final int t = i - delay;
        if (t < 0) return 10.0; // anticipation below baseline
        if (t <= 6) {
          return -34.0 * math.sin(math.pi * t / 6.0);
        }
        return 0.0;
      }

      // 'G' at x=108
      final double gy = letterOffset(1);
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(126, 80 + gy),
          Offset(102, 74 + gy),
          Offset(88, 98 + gy),
          Offset(102, 122 + gy),
          Offset(126, 118 + gy),
          Offset(126, 102 + gy),
          Offset(112, 102 + gy),
        ],
        color: const Color(0xFFEA580C),
        strokeWidth: 5.5,
      ));

      // 'O' at x=182
      final double oy = letterOffset(3);
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(182, 98 + oy),
        radius: 24,
        isEllipse: true,
        rx: 22,
        ry: oy < -15 ? 29 : 24,
        color: const Color(0xFF3B82F6),
        strokeWidth: 5.5,
      ));

      // '!' at x=246
      final double ey = letterOffset(5);
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: Offset(246, 70 + ey),
        p2: Offset(246, 106 + ey),
        color: const Color(0xFF8B5CF6),
        strokeWidth: 6.0,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(246, 120 + ey),
        radius: 4.0,
        color: const Color(0xFF8B5CF6),
        style: PaintingStyle.fill,
      ));

      if (i >= 6 && i <= 9) {
        _addBurstRays(anim, const Offset(246, 70), 12, 24, 5, const Color(0xFFF59E0B), strokeWidth: 2.5);
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Kinetic Word Bounce',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildLoadingMorphSpinnerProject() {
    const int frameCount = 16;
    const Offset center = Offset(180, 101);
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        TutorialProjectBuilder.buildCircleContent(
          center: center,
          radius: 48,
          color: const Color(0xFFE0F2FE),
          strokeWidth: 1.5,
        ),
        TutorialProjectBuilder.buildCircleContent(
          center: center,
          radius: 20,
          color: const Color(0xFFE2E8F0),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      final double baseAngle = 2 * math.pi * i / frameCount;
      final double pulseR = 16 + 7 * math.sin(2 * baseAngle);
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: center,
        radius: pulseR,
        color: const Color(0xFF6366F1),
        strokeWidth: 3.5,
      ));

      const List<Color> dotColors = [
        Color(0xFFEA580C),
        Color(0xFFF59E0B),
        Color(0xFF22C55E),
        Color(0xFF0EA5E9),
        Color(0xFF8B5CF6),
        Color(0xFFEC4899),
      ];
      for (int d = 0; d < 6; d++) {
        // Non-linear spacing so leading dots stretch ahead and bunch back up
        final double a = baseAngle + d * (math.pi / 3) + 0.25 * math.sin(baseAngle + d);
        final double orbitR = 46 + 5 * math.cos(baseAngle * 2 + d);
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: Offset(center.dx + orbitR * math.cos(a), center.dy + orbitR * math.sin(a)),
          radius: d == 0 ? 7.0 : 5.2,
          color: dotColors[d],
          style: PaintingStyle.fill,
        ));
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Motion Graphics Loader',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildCozyRainWindowProject() {
    const int frameCount = 16;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [];
      final List<Map<String, dynamic>> anim = [];

      // Slanted falling rain drops inside window region (looping in 4 lanes)
      for (int lane = 0; lane < 5; lane++) {
        final double u = ((i + lane * 3) % frameCount) / frameCount;
        final double rx = 104 + lane * 38.0 - u * 18;
        final double ry = 36 + u * 95;
        anim.add(TutorialProjectBuilder.buildStraightLineContent(
          p1: Offset(rx, ry),
          p2: Offset(rx - 7, ry + 16),
          color: const Color(0xFF38BDF8),
          strokeWidth: 2.2,
        ));
      }

      // Crescent moon
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: const [
          Offset(238, 42),
          Offset(226, 52),
          Offset(230, 66),
          Offset(244, 68),
        ],
        color: const Color(0xFFF59E0B),
        strokeWidth: 3.0,
      ));

      // Window frame + mullions
      anim.add(TutorialProjectBuilder.buildRectangleContent(
        p1: const Offset(82, 26),
        p2: const Offset(278, 152),
        color: const Color(0xFF1E293B),
        strokeWidth: 4.0,
      ));
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: const Offset(180, 26),
        p2: const Offset(180, 152),
        color: const Color(0xFF1E293B),
        strokeWidth: 2.5,
      ));
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: const Offset(82, 92),
        p2: const Offset(278, 92),
        color: const Color(0xFF1E293B),
        strokeWidth: 2.5,
      ));

      // Cozy mug on windowsill + curling rising steam
      anim.add(TutorialProjectBuilder.buildRectangleContent(
        p1: const Offset(198, 136),
        p2: const Offset(228, 166),
        color: const Color(0xFFEA580C),
        strokeWidth: 3.5,
      ));
      final double sp = 2 * math.pi * i / frameCount;
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          const Offset(213, 132),
          Offset(207 + 6 * math.sin(sp), 120),
          Offset(219 + 6 * math.sin(sp + 1.5), 108),
          Offset(210 + 5 * math.sin(sp + 3.0), 96),
        ],
        color: const Color(0xFF94A3B8),
        strokeWidth: 2.4,
      ));

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Cozy Lofi Rain Loop',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildRocketLaunchStoryProject() {
    const int frameCount = 20;
    const double padY = 172.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        _ground(padY),
        TutorialProjectBuilder.buildStraightLineContent(
          p1: const Offset(180, 20),
          p2: const Offset(180, padY),
          color: const Color(0xFFE2E8F0),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      double ry = 132.0;
      double shakeX = 0.0;
      double smokeProgress = 0.0;

      if (i <= 5) {
        shakeX = i.isEven ? -2.5 : 2.5;
        smokeProgress = i / 5.0;
      } else {
        final double u = (i - 5) / 14.0;
        ry = 132.0 - 118.0 * u * u;
        smokeProgress = 1.0;
      }

      final Offset rc = Offset(180 + shakeX, ry);

      // Smoke billows on pad
      if (i >= 2) {
        final double spread = smokeProgress * 58 + (i > 6 ? (i - 6) * 2.5 : 0);
        final double rad = 11 + smokeProgress * 12;
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: Offset(180 - spread, padY - 10),
          radius: rad,
          color: const Color(0xFF94A3B8),
          strokeWidth: 2.8,
        ));
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: Offset(180 + spread, padY - 10),
          radius: rad,
          color: const Color(0xFF94A3B8),
          strokeWidth: 2.8,
        ));
      }

      // Thrust flame
      if (i >= 3) {
        final double flameLen = i <= 5 ? 16.0 : 34.0 + (i.isEven ? 6 : 0);
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            Offset(rc.dx - 10, rc.dy + 26),
            Offset(rc.dx, rc.dy + 26 + flameLen),
            Offset(rc.dx + 10, rc.dy + 26),
          ],
          color: const Color(0xFFF59E0B),
          strokeWidth: 4.0,
        ));
      }

      // Rocket hull + nose + fins + porthole
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(rc.dx, rc.dy - 34),
          Offset(rc.dx + 14, rc.dy - 8),
          Offset(rc.dx + 14, rc.dy + 24),
          Offset(rc.dx - 14, rc.dy + 24),
          Offset(rc.dx - 14, rc.dy - 8),
          Offset(rc.dx, rc.dy - 34),
        ],
        color: const Color(0xFF1E293B),
        strokeWidth: 3.8,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(rc.dx, rc.dy + 2),
        radius: 6,
        color: const Color(0xFF38BDF8),
        strokeWidth: 2.8,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(rc.dx - 14, rc.dy + 10),
          Offset(rc.dx - 24, rc.dy + 26),
          Offset(rc.dx - 14, rc.dy + 24),
        ],
        color: const Color(0xFFEF4444),
        strokeWidth: 3.0,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(rc.dx + 14, rc.dy + 10),
          Offset(rc.dx + 24, rc.dy + 26),
          Offset(rc.dx + 14, rc.dy + 24),
        ],
        color: const Color(0xFFEF4444),
        strokeWidth: 3.0,
      ));

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Rocket Countdown Launch',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildFlowerBloomTimelapseProject() {
    const int frameCount = 18;
    const double soilY = 172.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [
        _ground(soilY),
        TutorialProjectBuilder.buildCircleContent(
          center: const Offset(180, 72),
          radius: 38,
          color: const Color(0xFFFCE7F3),
          strokeWidth: 1.5,
        ),
      ];
      final List<Map<String, dynamic>> anim = [];

      final double grow = (i / 10.0).clamp(0.0, 1.0);
      final double topY = soilY - 100 * grow;
      final double sway = math.sin(grow * math.pi) * 8.0;

      // Growing curved stem
      if (grow > 0.05) {
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            const Offset(180, soilY),
            Offset(180 - sway, soilY - 50 * grow),
            Offset(180, topY),
          ],
          color: const Color(0xFF16A34A),
          strokeWidth: 4.0,
        ));
      } else {
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: const Offset(180, soilY - 6),
          radius: 5,
          color: const Color(0xFF16A34A),
          strokeWidth: 3.0,
        ));
      }

      // Unfurling leaves mid-stem (f5+)
      if (i >= 5) {
        final double leafOpen = ((i - 4) / 6.0).clamp(0.0, 1.0);
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            const Offset(175, 134),
            Offset(175 - 24 * leafOpen, 122 - 6 * leafOpen),
            Offset(175 - 12 * leafOpen, 136),
          ],
          color: const Color(0xFF22C55E),
          strokeWidth: 3.0,
        ));
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            const Offset(180, 118),
            Offset(180 + 24 * leafOpen, 106 - 6 * leafOpen),
            Offset(180 + 12 * leafOpen, 120),
          ],
          color: const Color(0xFF22C55E),
          strokeWidth: 3.0,
        ));
      }

      // Bud -> 6 blooming petals (f9..17)
      if (i >= 9) {
        final double bloom = ((i - 9) / 8.0).clamp(0.0, 1.0);
        final Offset head = Offset(180, topY);
        const int petals = 6;
        final double reach = 8 + 24 * bloom;
        for (int p = 0; p < petals; p++) {
          final double a = (2 * math.pi * p / petals) - math.pi / 2;
          anim.add(TutorialProjectBuilder.buildCircleContent(
            center: Offset(head.dx + reach * 0.65 * math.cos(a), head.dy + reach * 0.65 * math.sin(a)),
            radius: 6 + 6 * bloom,
            color: const Color(0xFFEC4899),
            strokeWidth: 3.0,
          ));
        }
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: head,
          radius: 6 + 4 * bloom,
          color: const Color(0xFFF59E0B),
          style: PaintingStyle.fill,
        ));
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Blooming Flower Story',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildCameraZoomStoryboardProject() {
    const int frameCount = 16;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [];
      final List<Map<String, dynamic>> anim = [];

      // Rule-of-thirds viewfinder guide
      guide.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: const Offset(120, 20),
        p2: const Offset(120, 182),
        color: const Color(0xFFE2E8F0),
        strokeWidth: 1.2,
      ));
      guide.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: const Offset(240, 20),
        p2: const Offset(240, 182),
        color: const Color(0xFFE2E8F0),
        strokeWidth: 1.2,
      ));
      guide.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: const Offset(30, 74),
        p2: const Offset(330, 74),
        color: const Color(0xFFE2E8F0),
        strokeWidth: 1.2,
      ));
      guide.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: const Offset(30, 136),
        p2: const Offset(330, 136),
        color: const Color(0xFFE2E8F0),
        strokeWidth: 1.2,
      ));

      // Eased push-in camera zoom factor 1.0 -> 2.15
      final double ease = (1 - math.cos(math.pi * (i / (frameCount - 1)))) / 2.0;
      final double zoom = 1.0 + 1.15 * ease;

      Offset projectPt(Offset scenePt) {
        const Offset focus = Offset(180, 92);
        return Offset(
          focus.dx + (scenePt.dx - focus.dx) * zoom,
          focus.dy + (scenePt.dy - focus.dy) * zoom,
        );
      }

      // Dramatic rising sun behind hero
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: projectPt(const Offset(180, 86)),
        radius: 26 * zoom,
        color: const Color(0xFFF59E0B),
        strokeWidth: 2.5,
      ));

      // Distant horizon & cliff edge
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          projectPt(const Offset(50, 148)),
          projectPt(const Offset(145, 132)),
          projectPt(const Offset(215, 132)),
          projectPt(const Offset(280, 165)),
        ],
        color: const Color(0xFF475569),
        strokeWidth: 3.2,
      ));

      // Lone hero silhouette + flowing scarf
      final double scarfWave = math.sin(2 * math.pi * i / frameCount) * 6;
      final Offset head = projectPt(const Offset(180, 78));
      final Offset shoulder = projectPt(const Offset(180, 92));
      final Offset hip = projectPt(const Offset(180, 114));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: head,
        radius: 8 * zoom,
        color: const Color(0xFF0F172A),
        strokeWidth: 3.0,
      ));
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: shoulder,
        p2: hip,
        color: const Color(0xFF0F172A),
        strokeWidth: 3.5 * (0.7 + 0.3 * zoom),
      ));
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: hip,
        p2: projectPt(const Offset(170, 132)),
        color: const Color(0xFF0F172A),
        strokeWidth: 3.0,
      ));
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: hip,
        p2: projectPt(const Offset(190, 132)),
        color: const Color(0xFF0F172A),
        strokeWidth: 3.0,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          shoulder,
          projectPt(Offset(158, 90 + scarfWave * 0.5)),
          projectPt(Offset(138, 95 + scarfWave)),
        ],
        color: const Color(0xFFEF4444),
        strokeWidth: 3.2 * (0.7 + 0.3 * zoom),
      ));

      // Animated storyboard camera crop brackets shrinking inward visually
      final double inset = 46 * (1 - ease);
      anim.add(TutorialProjectBuilder.buildRectangleContent(
        p1: Offset(32 + inset, 22 + inset * 0.56),
        p2: Offset(328 - inset, 180 - inset * 0.56),
        color: const Color(0xFF3B82F6),
        strokeWidth: 2.2,
      ));

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Cinematic Camera Push-In',
      fps: 12,
      canvases: canvases,
    );
  }

  // =========================================================================
  // CATEGORY 9 ADDITIONS: MASTER PRACTICE
  // =========================================================================
  static Map<String, dynamic> _buildTwoCharacterPassProject() {
    const int frameCount = 20;
    const double floorY = 170.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [];
      final List<Map<String, dynamic>> anim = [];

      guide.add(_ground(floorY));

      // Parabolic pass guide between thrower release (98, 92) and catch (258, 98)
      final List<Offset> passArc = [];
      for (int s = 0; s <= 16; s++) {
        final double u = s / 16.0;
        passArc.add(Offset(
          98 + 160 * u,
          92 + 6 * u - 68 * math.sin(u * math.pi),
        ));
      }
      guide.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: passArc,
        color: const Color(0xFFE2E8F0),
        strokeWidth: 1.6,
      ));

      // --- Left Character: Thrower (winds back 0..4, whips 5..6, follows & watches 7..19) ---
      double wind = 0.0;
      double throwFwd = 0.0;
      if (i <= 4) {
        wind = i / 4.0;
      } else if (i <= 6) {
        throwFwd = (i - 4) / 2.0;
      } else {
        throwFwd = math.max(0.0, 1.0 - (i - 6) / 6.0);
      }

      final double tLean = -10.0 * wind + 14.0 * throwFwd;
      final Offset tHip = Offset(72 + tLean * 0.3, floorY - 36 + 5 * wind);
      final Offset tShoulder = Offset(tHip.dx + tLean * 0.7, tHip.dy - 26);
      final Offset tHead = Offset(tShoulder.dx + 3, tShoulder.dy - 14);
      final Offset throwHand = Offset(
        tShoulder.dx - 24 * wind + 26 * throwFwd + 8 * (1 - wind) * (1 - throwFwd),
        tShoulder.dy - 10 * wind - 14 * throwFwd + 4,
      );
      final Offset throwElbow = Offset(
        (tShoulder.dx + throwHand.dx) * 0.5 - 4,
        (tShoulder.dy + throwHand.dy) * 0.5 + 8,
      );

      _drawStickPose(
        anim,
        hip: tHip,
        shoulder: tShoulder,
        head: tHead,
        headRadius: 10.5,
        frontElbow: throwElbow,
        frontHand: throwHand,
        backElbow: Offset(tShoulder.dx + 8, tShoulder.dy + 10),
        backHand: Offset(tShoulder.dx + 16, tShoulder.dy + 14),
        frontKnee: Offset(tHip.dx + 14 + 4 * throwFwd, floorY - 18),
        frontFoot: Offset(tHip.dx + 18 + 6 * throwFwd, floorY),
        backKnee: Offset(tHip.dx - 12, floorY - 18),
        backFoot: Offset(tHip.dx - 18, floorY),
        accentColor: const Color(0xFF2563EB),
      );

      // --- Right Character: Receiver (tracks 0..12, catches 13, cushioned recoil 14..17, settles 18..19) ---
      double recoil = 0.0;
      if (i >= 13 && i <= 16) {
        recoil = math.sin((i - 13) / 3.0 * math.pi * 0.65);
      } else if (i > 16) {
        recoil = math.max(0.0, 0.85 * (1.0 - (i - 16) / 3.0));
      }

      final Offset rHip = Offset(286 + 10 * recoil, floorY - 36 + 11 * recoil);
      final Offset rShoulder = Offset(rHip.dx - 4 + 8 * recoil, rHip.dy - 26);
      final Offset rHead = Offset(rShoulder.dx - 3, rShoulder.dy - 14);
      final Offset catchHand = Offset(
        258 + 14 * recoil,
        98 + 20 * recoil,
      );
      final Offset catchElbow = Offset(
        (rShoulder.dx + catchHand.dx) * 0.5 + 2,
        (rShoulder.dy + catchHand.dy) * 0.5 + 10,
      );

      _drawStickPose(
        anim,
        hip: rHip,
        shoulder: rShoulder,
        head: rHead,
        headRadius: 10.5,
        frontElbow: catchElbow,
        frontHand: catchHand,
        backElbow: Offset(rShoulder.dx - 8, rShoulder.dy + 4),
        backHand: Offset(catchHand.dx + 2, catchHand.dy + 6),
        frontKnee: Offset(rHip.dx - 16, floorY - 16 + 4 * recoil),
        frontFoot: Offset(rHip.dx - 18, floorY),
        backKnee: Offset(rHip.dx + 12, floorY - 17 + 4 * recoil),
        backFoot: Offset(rHip.dx + 18, floorY),
        accentColor: const Color(0xFF10B981),
      );

      // --- Ball trajectory & eye-line cue ---
      Offset ballPos;
      if (i <= 5) {
        ballPos = throwHand;
      } else if (i <= 13) {
        final double raw = (i - 5) / 8.0;
        // Subtle apex ease for hang time
        final double u = 0.5 + 0.5 * math.sin((raw - 0.5) * math.pi) * 0.22 + (raw - 0.5) * 0.78;
        ballPos = Offset(
          98 + 160 * u,
          92 + 6 * u - 68 * math.sin(u * math.pi),
        );
      } else {
        ballPos = Offset(catchHand.dx - 4, catchHand.dy - 2);
      }

      // Faint eye-line sight rays tracking the ball mid-air
      if (i >= 6 && i <= 12) {
        guide.add(TutorialProjectBuilder.buildStraightLineContent(
          p1: tHead,
          p2: ballPos,
          color: const Color(0x6694A3B8),
          strokeWidth: 1.2,
        ));
        guide.add(TutorialProjectBuilder.buildStraightLineContent(
          p1: rHead,
          p2: ballPos,
          color: const Color(0x6694A3B8),
          strokeWidth: 1.2,
        ));
      }

      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: ballPos,
        radius: 9.0,
        color: const Color(0xFFF97316),
        strokeWidth: 3.0,
        style: PaintingStyle.fill,
      ));

      // Catch impact spark at i == 13..14
      if (i == 13 || i == 14) {
        _addBurstRays(anim, catchHand, 12, 22, 5, const Color(0xFFF59E0B), strokeWidth: 2.2);
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Ball Toss & Catch (2 Characters)',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildSwordComboThreeHitProject() {
    const int frameCount = 24;
    const double floorY = 172.0;
    const Offset dummyCenter = Offset(268, 122);
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [];
      final List<Map<String, dynamic>> anim = [];

      guide.add(_ground(floorY));

      // Sparring dummy / target pillar on right (shudders on hits!)
      final bool hitShake = i == 3 || i == 4 || i == 10 || i == 11 || i == 18 || i == 19;
      final double dxShake = hitShake ? ((i % 2 == 0) ? 5.0 : -4.0) : 0.0;
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: Offset(dummyCenter.dx + dxShake, floorY),
        p2: Offset(dummyCenter.dx + dxShake, floorY - 58),
        color: const Color(0xFF94A3B8),
        strokeWidth: 4.0,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: Offset(dummyCenter.dx + dxShake, floorY - 70),
        radius: 11,
        color: hitShake ? const Color(0xFFEF4444) : const Color(0xFF64748B),
        strokeWidth: 3.2,
      ));

      // 3-Hit Combo Choreography across 24 frames:
      // Hit 1 (F0..6): Diagonal down-slash lunge
      // Hit 2 (F7..13): Rising uppercut slash
      // Hit 3 (F14..23): Vaulting overhead ground slam finisher
      double heroX;
      double jumpY = 0.0;
      double bladeAngle;
      double reach = 18.0;

      if (i <= 6) {
        final double u = (i - 2).clamp(0, 2) / 2.0;
        heroX = 104 + 44 * u;
        bladeAngle = i <= 1 ? -2.3 : (-2.1 + 2.7 * u);
      } else if (i <= 13) {
        final double u = (i - 9).clamp(0, 2) / 2.0;
        heroX = 148 + 38 * u;
        bladeAngle = i <= 8 ? 1.5 : (1.5 - 3.1 * u);
        jumpY = i >= 10 && i <= 12 ? 8.0 : 0.0;
      } else {
        if (i <= 17) {
          final double u = (i - 14) / 3.0;
          heroX = 186 + 24 * u;
          jumpY = 44.0 * math.sin(u * math.pi * 0.65);
          bladeAngle = -1.6 - 0.7 * u;
        } else {
          heroX = 212;
          jumpY = 0.0;
          bladeAngle = 0.25;
          reach = 22.0;
        }
      }

      final double crouch = (i == 0 || i == 1 || i >= 18) ? 10.0 : 0.0;
      final Offset hip = Offset(heroX, floorY - 36 - jumpY + crouch);
      final Offset shoulder = Offset(heroX + 10, hip.dy - 24);
      final Offset head = Offset(shoulder.dx + 4, shoulder.dy - 14);
      final Offset hand = Offset(shoulder.dx + reach, shoulder.dy + (i >= 18 ? 10 : -2));
      final Offset tip = Offset(hand.dx + 64 * math.cos(bladeAngle), hand.dy + 64 * math.sin(bladeAngle));

      _drawStickPose(
        anim,
        hip: hip,
        shoulder: shoulder,
        head: head,
        headRadius: 10.0,
        frontElbow: Offset((shoulder.dx + hand.dx) * 0.5 - 3, (shoulder.dy + hand.dy) * 0.5 + 4),
        frontHand: hand,
        backElbow: Offset(shoulder.dx - 12, shoulder.dy + 6),
        backHand: Offset(shoulder.dx - 20, shoulder.dy + 12),
        frontKnee: Offset(hip.dx + 16, math.min(floorY - 8, hip.dy + 18)),
        frontFoot: Offset(hip.dx + 18, math.min(floorY, hip.dy + 36)),
        backKnee: Offset(hip.dx - 16, math.min(floorY - 8, hip.dy + 18)),
        backFoot: Offset(hip.dx - 28, math.min(floorY, hip.dy + 36)),
        accentColor: const Color(0xFFEA580C),
      );

      // Blade + Smears per combo hit
      if (i == 2 || i == 3) {
        final List<Offset> arc1 = [];
        for (double a = -2.0; a <= 0.65; a += 0.2) {
          arc1.add(Offset(hand.dx + 68 * math.cos(a), hand.dy + 68 * math.sin(a)));
        }
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: arc1,
          color: const Color(0xFF06B6D4),
          strokeWidth: 6.0,
        ));
      } else if (i == 9 || i == 10) {
        final List<Offset> arc2 = [];
        for (double a = 1.4; a >= -1.6; a -= 0.2) {
          arc2.add(Offset(hand.dx + 68 * math.cos(a), hand.dy + 68 * math.sin(a)));
        }
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: arc2,
          color: const Color(0xFF8B5CF6),
          strokeWidth: 6.0,
        ));
      } else if (i == 18 || i == 19) {
        final List<Offset> arc3 = [];
        for (double a = -2.1; a <= 0.3; a += 0.18) {
          arc3.add(Offset(hand.dx + 72 * math.cos(a), hand.dy + 72 * math.sin(a)));
        }
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: arc3,
          color: const Color(0xFFF59E0B),
          strokeWidth: 7.0,
        ));
      }

      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: hand,
        p2: tip,
        color: const Color(0xFF1D4ED8),
        strokeWidth: 4.5,
      ));

      // Impact sparks & finisher ground shockwave
      if (i == 3 || i == 4 || i == 10 || i == 11) {
        _addBurstRays(anim, dummyCenter, 10, 26, 6, const Color(0xFFF59E0B), strokeWidth: 2.4);
      }
      if (i >= 18 && i <= 21) {
        final double waveR = 14.0 + (i - 18) * 18.0;
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            Offset(tip.dx - waveR, floorY),
            Offset(tip.dx, floorY - math.max(4.0, 22 - (i - 18) * 5)),
            Offset(tip.dx + waveR, floorY),
          ],
          color: const Color(0xFFEF4444),
          strokeWidth: 3.0,
        ));
        _addBurstRays(anim, Offset(tip.dx, floorY - 4), waveR * 0.4, waveR * 0.9, 6, const Color(0xFFF97316), strokeWidth: 2.2);
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: '3-Hit Combo & Finisher',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildDrapeCapeWindProject() {
    const int frameCount = 16;
    const double floorY = 174.0;
    const Offset shoulderPinTop = Offset(94, 78);
    const Offset shoulderPinBot = Offset(92, 92);
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [];
      final List<Map<String, dynamic>> anim = [];

      guide.add(_ground(floorY));

      // Wind direction streaks guide
      for (int w = 0; w < 2; w++) {
        final double wy = 58 + w * 62.0;
        final double shift = ((i * 22.0) + w * 90) % 240;
        guide.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            Offset(70 + shift * 0.4, wy),
            Offset(120 + shift * 0.4, wy - 3),
          ],
          color: const Color(0xFFBAE6FD),
          strokeWidth: 1.5,
        ));
      }

      // Heroic figure silhouette facing right against wind
      _drawStickPose(
        anim,
        hip: const Offset(88, 128),
        shoulder: const Offset(92, 82),
        head: const Offset(96, 62),
        headRadius: 11.0,
        frontElbow: const Offset(104, 100),
        frontHand: const Offset(96, 118),
        backElbow: const Offset(76, 98),
        backHand: const Offset(80, 118),
        frontKnee: const Offset(102, 150),
        frontFoot: const Offset(108, floorY),
        backKnee: const Offset(74, 150),
        backFoot: const Offset(68, floorY),
        accentColor: const Color(0xFF2563EB),
      );

      // Travelling continuous S-wave cape cloth
      final double t = i * 2 * math.pi / frameCount;
      final List<Offset> topEdge = [];
      final List<Offset> botEdge = [];
      final List<Offset> crease1 = [];
      final List<Offset> crease2 = [];

      const int samples = 14;
      for (int s = 0; s <= samples; s++) {
        final double u = s / samples; // 0 (collar) -> 1 (trailing hem)
        final double x = shoulderPinTop.dx + 195 * u;
        final double amp = 4.0 + 24.0 * u * u;
        final double wave = math.sin(u * 4.8 - t);
        final double wave2 = math.cos(u * 6.2 - t - 0.5);

        final double topY = shoulderPinTop.dy + 12 * u + amp * wave;
        final double botY = shoulderPinBot.dy + 52 * u + (amp + 5) * (wave * 0.85 + wave2 * 0.25);

        topEdge.add(Offset(x, topY));
        botEdge.add(Offset(x, botY));
        if (s >= 2) {
          crease1.add(Offset(x, topY * 0.65 + botY * 0.35 + 4 * wave2));
          crease2.add(Offset(x, topY * 0.32 + botY * 0.68 - 4 * wave));
        }
      }

      // Clasp pin highlight
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: shoulderPinTop,
        radius: 4.0,
        color: const Color(0xFFF59E0B),
        strokeWidth: 2.0,
        style: PaintingStyle.fill,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: topEdge,
        color: const Color(0xFFDC2626),
        strokeWidth: 4.0,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: botEdge,
        color: const Color(0xFFB91C1C),
        strokeWidth: 3.8,
      ));
      // Fluttering vertical trailing edge connecting top & bottom hems
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          topEdge.last,
          Offset((topEdge.last.dx + botEdge.last.dx) * 0.5 - 10 * math.cos(t), (topEdge.last.dy + botEdge.last.dy) * 0.5),
          botEdge.last,
        ],
        color: const Color(0xFFDC2626),
        strokeWidth: 3.5,
      ));
      // Interior fold lines teaching volume wave
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: crease1,
        color: const Color(0xFFFCA5A5),
        strokeWidth: 2.0,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: crease2,
        color: const Color(0xFFF87171),
        strokeWidth: 1.8,
      ));

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Hero Cape & Cloth Wave',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildDynamicTurnaround360Project() {
    const int frameCount = 16;
    const double cx = 180.0;
    const double floorY = 176.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [];
      final List<Map<String, dynamic>> anim = [];

      // Turnaround alignment guides (crown, shoulders, hips, floor, center plumb line)
      guide.add(_ground(floorY));
      for (final double gy in const [40.0, 82.0, 124.0]) {
        guide.add(TutorialProjectBuilder.buildStraightLineContent(
          p1: Offset(90, gy),
          p2: Offset(270, gy),
          color: const Color(0xFFE2E8F0),
          strokeWidth: 1.4,
        ));
      }
      guide.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: const Offset(cx, 30),
        p2: const Offset(cx, floorY),
        color: const Color(0xFFCBD5E1),
        strokeWidth: 1.4,
      ));

      final double theta = 2 * math.pi * i / frameCount;
      final double c = math.cos(theta); // +1 Front, -1 Back
      final double s = math.sin(theta); // +1 Right profile, -1 Left profile

      // 3D helper projecting cylindrical body coordinates (sideX, depthZ) onto canvas X
      double projX(double sideX, double depthZ) => cx + sideX * c + depthZ * s;
      double depthOf(double sideX, double depthZ) => -sideX * s + depthZ * c;

      final double torsoHalfW = 16.0 * c.abs() + 6.0;
      final double hipHalfW = 12.0 * c.abs() + 5.0;

      // Head sphere + rotating direction brow/nose line (hidden when facing away)
      const Offset headC = Offset(cx, 56);
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: headC,
        radius: 15,
        color: const Color(0xFF0F172A),
        strokeWidth: 3.6,
      ));
      if (c > -0.25) {
        final double noseX = projX(0, 14);
        anim.add(TutorialProjectBuilder.buildCircleContent(
          center: Offset(noseX, 55),
          radius: 3.0,
          color: const Color(0xFFEA580C),
          strokeWidth: 1.5,
          style: PaintingStyle.fill,
        ));
      } else {
        // Back-of-head collar seam indicator
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            Offset(cx - 8, 66),
            Offset(cx, 70),
            Offset(cx + 8, 66),
          ],
          color: const Color(0xFF64748B),
          strokeWidth: 2.2,
        ));
      }

      // Volumetric ribcage & pelvis outline showing clean foreshortening
      anim.add(TutorialProjectBuilder.buildRectangleContent(
        p1: Offset(cx - torsoHalfW, 82),
        p2: Offset(cx + torsoHalfW, 124),
        color: const Color(0xFF3B82F6),
        strokeWidth: 3.2,
      ));
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: Offset(cx - hipHalfW, 124),
        p2: Offset(cx + hipHalfW, 124),
        color: const Color(0xFF0F172A),
        strokeWidth: 3.2,
      ));

      // Project left (+18) & right (-18) limbs with true depth sorting
      final List<({double side, Color color})> sides = [
        (side: -1.0, color: const Color(0xFF64748B)),
        (side: 1.0, color: const Color(0xFFEA580C)),
      ];
      sides.sort((a, b) => depthOf(a.side * 22, 0).compareTo(depthOf(b.side * 22, 0)));

      for (final limb in sides) {
        final double sd = limb.side;
        final double shoulderX = projX(sd * 19, 0);
        final double elbowX = projX(sd * 23, -4);
        final double handX = projX(sd * 22, 6);
        final double hipX = projX(sd * 11, 0);
        final double kneeX = projX(sd * 12, 3);
        final double footX = projX(sd * 12, 0);

        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [Offset(shoulderX, 84), Offset(elbowX, 108), Offset(handX, 130)],
          color: limb.color,
          strokeWidth: 3.4,
        ));
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [Offset(hipX, 124), Offset(kneeX, 150), Offset(footX, floorY)],
          color: limb.side > 0 ? const Color(0xFF0F172A) : const Color(0xFF64748B),
          strokeWidth: 3.8,
        ));
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: '360° Body Turnaround',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildHeavyMonsterStompProject() {
    const int frameCount = 20;
    const double baseFloorY = 166.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [];
      final List<Map<String, dynamic>> anim = [];

      // Camera shake offset triggered by stomp impact at frame 8
      double camDx = 0.0;
      double camDy = 0.0;
      if (i == 8) {
        camDy = 11.0;
      } else if (i == 9) {
        camDx = -5.0;
        camDy = -9.0;
      } else if (i >= 10 && i <= 15) {
        final double damp = 1.0 - (i - 10) / 6.0;
        camDx = (i % 2 == 0 ? 4.5 : -4.5) * damp;
        camDy = (i % 2 == 0 ? 6.0 : -5.5) * damp;
      }

      final double floorY = baseFloorY + camDy;

      // Camera boundary guide shakes slightly to highlight viewport rattle
      guide.add(TutorialProjectBuilder.buildRectangleContent(
        p1: Offset(16 + camDx * 0.4, 14 + camDy * 0.4),
        p2: Offset(344 + camDx * 0.4, 190 + camDy * 0.4),
        color: const Color(0xFFCBD5E1),
        strokeWidth: 1.5,
      ));

      // Shaking horizon ground + background silhouette boulders
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: Offset(14 + camDx, floorY),
        p2: Offset(346 + camDx, floorY),
        color: const Color(0xFF334155),
        strokeWidth: 3.0,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(260 + camDx, floorY),
          Offset(280 + camDx, floorY - 26),
          Offset(312 + camDx, floorY - 18),
          Offset(328 + camDx, floorY),
        ],
        color: const Color(0xFF94A3B8),
        strokeWidth: 2.8,
      ));

      // Monster leg lifting (0..4), towering hold (5..6), crashing down (7..8), settled (9..19)
      double footBottomY;
      if (i <= 4) {
        final double u = i / 4.0;
        footBottomY = baseFloorY - 20 - 82 * (1 - (1 - u) * (1 - u));
      } else if (i <= 6) {
        footBottomY = 60.0 + (i - 5) * -3.0; // tense apex hang
      } else if (i == 7) {
        footBottomY = 122.0; // high-speed descent blur
      } else {
        footBottomY = floorY;
      }

      // Colossal armored leg & foot descending from top frame
      final double footLeft = 104 + camDx;
      final double footRight = 196 + camDx;
      anim.add(TutorialProjectBuilder.buildRectangleContent(
        p1: Offset(footLeft + 14, -10),
        p2: Offset(footRight - 22, footBottomY - 26),
        color: const Color(0xFF1E293B),
        strokeWidth: 4.5,
      ));
      anim.add(TutorialProjectBuilder.buildRectangleContent(
        p1: Offset(footLeft, footBottomY - 28),
        p2: Offset(footRight, footBottomY),
        color: const Color(0xFF0F172A),
        strokeWidth: 4.5,
      ));
      // Toe claws
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: Offset(footRight, footBottomY - 12),
        p2: Offset(footRight + 14, footBottomY),
        color: const Color(0xFFEA580C),
        strokeWidth: 3.8,
      ));

      // Vertical speed lines during plunge (i == 7)
      if (i == 7) {
        for (final double sx in const [116, 146, 178]) {
          anim.add(TutorialProjectBuilder.buildStraightLineContent(
            p1: Offset(sx, 20),
            p2: Offset(sx, 86),
            color: const Color(0xFF38BDF8),
            strokeWidth: 2.4,
          ));
        }
      }

      // Impact crater fissures & flying rock debris on i = 8..19
      if (i >= 8) {
        final double tDebris = (i - 8) / 11.0;
        anim.add(TutorialProjectBuilder.buildSmoothLineContent(
          points: [
            Offset(footRight - 8, floorY),
            Offset(footRight + 16, floorY + 7),
            Offset(footRight + 32, floorY + 2),
          ],
          color: const Color(0xFF475569),
          strokeWidth: 2.5,
        ));
        if (i <= 11) {
          _addBurstRays(anim, Offset(footRight + 4, floorY - 4), 10, 26 + (i - 8) * 6, 5, const Color(0xFFF59E0B), strokeWidth: 2.4);
        }

        // Launch 3 rock chunks on ballistic arcs
        for (final ({double x0, double vx, double vy, double r}) rock in const [
          (x0: 210, vx: 68, vy: 115, r: 5.5),
          (x0: 226, vx: 95, vy: 88, r: 4.2),
          (x0: 96, vx: -58, vy: 98, r: 5.0),
        ]) {
          final double rx = rock.x0 + rock.vx * tDebris;
          final double ry = math.min(
            floorY - rock.r,
            baseFloorY - 6 - rock.vy * tDebris + 135 * tDebris * tDebris,
          );
          anim.add(TutorialProjectBuilder.buildCircleContent(
            center: Offset(rx, ry),
            radius: rock.r,
            color: const Color(0xFF64748B),
            strokeWidth: 2.5,
            style: PaintingStyle.fill,
          ));
        }
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: 'Giant Stomp & Camera Shake',
      fps: 12,
      canvases: canvases,
    );
  }

  static Map<String, dynamic> _buildPerspectiveChaseTunnelProject() {
    const int frameCount = 16;
    const Offset vp = Offset(180, 90);
    const double halfW = 165.0;
    const double halfH = 82.0;
    final List<Map<String, dynamic>> canvases = [];

    for (int i = 0; i < frameCount; i++) {
      final List<Map<String, dynamic>> guide = [];
      final List<Map<String, dynamic>> anim = [];

      // 1-point perspective guide rails radiating from vanishing point
      for (final Offset corner in const [
        Offset(15, 8),
        Offset(345, 8),
        Offset(15, 172),
        Offset(345, 172),
      ]) {
        guide.add(TutorialProjectBuilder.buildStraightLineContent(
          p1: vp,
          p2: corner,
          color: const Color(0xFFE2E8F0),
          strokeWidth: 1.4,
        ));
      }
      guide.add(TutorialProjectBuilder.buildCircleContent(
        center: vp,
        radius: 3.5,
        color: const Color(0xFF94A3B8),
        strokeWidth: 1.5,
        style: PaintingStyle.fill,
      ));

      // Exponentially accelerating corridor portals scrolling forward seamlessly
      final double uLoop = i / frameCount;
      const int portalCount = 6;
      for (int p = 0; p < portalCount; p++) {
        final double z = (p + uLoop) / portalCount; // 0..1 depth parameter
        final double scale = 0.08 + 0.92 * math.pow(z, 2.25);
        final double rx = halfW * scale;
        final double ry = halfH * scale;
        final Color frameColor = z > 0.72
            ? const Color(0xFF1D4ED8)
            : (z > 0.4 ? const Color(0xFF3B82F6) : const Color(0xFF93C5FD));

        anim.add(TutorialProjectBuilder.buildRectangleContent(
          p1: Offset(vp.dx - rx, vp.dy - ry),
          p2: Offset(vp.dx + rx, vp.dy + ry),
          color: frameColor,
          strokeWidth: 1.6 + 2.4 * z,
        ));
      }

      // Dynamic runner viewed from behind dashing toward vanishing point
      final double runPhase = 2 * math.pi * (i / 8.0);
      final double bob = math.sin(runPhase * 2).abs() * 4.5;
      final double lean = math.sin(runPhase) * 3.5;

      final Offset hip = Offset(180 + lean * 0.4, 146 - bob);
      final Offset shoulder = Offset(180 + lean * 0.8, 126 - bob);
      final Offset head = Offset(180 + lean, 114 - bob);

      final double leftSwing = math.sin(runPhase);
      final double rightSwing = -leftSwing;

      // Arms pumping dynamically
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(shoulder.dx - 11, shoulder.dy),
          Offset(shoulder.dx - 16, shoulder.dy + 9 + leftSwing * 7),
          Offset(shoulder.dx - 11, shoulder.dy + 14 - leftSwing * 6),
        ],
        color: const Color(0xFFEA580C),
        strokeWidth: 3.4,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(shoulder.dx + 11, shoulder.dy),
          Offset(shoulder.dx + 16, shoulder.dy + 9 + rightSwing * 7),
          Offset(shoulder.dx + 11, shoulder.dy + 14 - rightSwing * 6),
        ],
        color: const Color(0xFF0F172A),
        strokeWidth: 3.4,
      ));

      // Torso & head
      anim.add(TutorialProjectBuilder.buildStraightLineContent(
        p1: hip,
        p2: shoulder,
        color: const Color(0xFF0F172A),
        strokeWidth: 5.0,
      ));
      anim.add(TutorialProjectBuilder.buildCircleContent(
        center: head,
        radius: 8.5,
        color: const Color(0xFF0F172A),
        strokeWidth: 3.2,
      ));

      // Alternating stride legs foreshortening toward center
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(hip.dx - 7, hip.dy),
          Offset(hip.dx - 9, hip.dy + 16 - leftSwing * 6),
          Offset(hip.dx - 7, 174 - math.max(0.0, leftSwing) * 14),
        ],
        color: const Color(0xFF475569),
        strokeWidth: 3.8,
      ));
      anim.add(TutorialProjectBuilder.buildSmoothLineContent(
        points: [
          Offset(hip.dx + 7, hip.dy),
          Offset(hip.dx + 9, hip.dy + 16 - rightSwing * 6),
          Offset(hip.dx + 7, 174 - math.max(0.0, rightSwing) * 14),
        ],
        color: const Color(0xFF0F172A),
        strokeWidth: 4.0,
      ));

      // Radial speed streaks around edges
      for (int s = 0; s < 4; s++) {
        final double angle = s * math.pi / 2 + 0.35 + (i % 4) * 0.12;
        anim.add(TutorialProjectBuilder.buildStraightLineContent(
          p1: Offset(vp.dx + 88 * math.cos(angle), vp.dy + 44 * math.sin(angle)),
          p2: Offset(vp.dx + 145 * math.cos(angle), vp.dy + 72 * math.sin(angle)),
          color: const Color(0xFFF59E0B),
          strokeWidth: 2.0,
        ));
      }

      canvases.add(TutorialProjectBuilder.wrapCanvas(guideHistory: guide, animHistory: anim));
    }

    return TutorialProjectBuilder.wrapProjectState(
      title: '1-Point Perspective Rush',
      fps: 12,
      canvases: canvases,
    );
  }
}
