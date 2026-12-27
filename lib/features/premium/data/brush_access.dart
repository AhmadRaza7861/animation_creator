/// Brush tiers, like FlipaClip: a few everyday brushes are free, a middle
/// group unlocks with one rewarded ad (all of them, for a while), and the
/// special brushes need Clipax Pro.
enum BrushTier { free, ad, pro }

/// What a free user must do before applying a brush.
enum BrushLock { none, ad, pro }

class BrushAccess {
  BrushAccess._();

  /// Everyday brushes: always free.
  static const Set<String> freeBrushes = <String>{
    'sketch',
    'crayon',
    'pencil',
    'brush',
    'highlighter',
    'airbrush',
    'ink',
    'watercolor',
    'charcoal',
    'chalk',
  };

  /// Unlocked together by one rewarded ad (see [TimedUnlockService]).
  static const Set<String> adBrushes = <String>{
    // Pens & inks
    'penSoft',
    'penChoppy',
    'roughPen',
    'dryBrush',
    'sponge',
    'bristle',
    'splatter',
    'spatter',
    'inkDrops',
    // Pencils & spray
    'pencilH',
    'pencilHB',
    'pencil6B',
    'spray',
    'stipple',
    // Patterns
    'pixel',
    'dots',
    'squares',
    'dash',
    'hatch',
    'scratches',
    // Fun stamps
    'hearts',
    'stars',
    'confetti',
    'sparkles',
    'bubbles',
    'glitter',
    // Nature
    'leaves',
    'petals',
    'grass',
    'cloud',
    'snowflake',
    'rainStreaks',
    'flame',
  };

  /// Every other brush is Pro.
  static BrushTier tierOf(String presetId) {
    if (freeBrushes.contains(presetId)) return BrushTier.free;
    if (adBrushes.contains(presetId)) return BrushTier.ad;
    return BrushTier.pro;
  }
}
