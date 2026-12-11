import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/services/analytics_service.dart';
import '../../../premium/data/store_region_service.dart';
import '../../../premium/data/premium_cache_service.dart';
import '../../../premium/presentation/screens/premium_screen.dart';
import '../../../premium/presentation/widgets/pro_unlock_sheet.dart';
import '../../data/tutorial_access_service.dart';
import '../../domain/template_model.dart';

/// Unlock sheet for a Pro tutorial: Clipax Pro unlocks every lesson, a
/// rewarded ad unlocks this lesson forever. Resolves to true when unlocked.
class TutorialUnlockSheet {
  TutorialUnlockSheet._();

  /// Call before opening or starting a tutorial. Resolves to true when the
  /// user may continue.
  ///
  /// - Unlocked tutorial: true right away.
  /// - Russian users ([StoreRegionService.isRussianUser]: Russian App Store
  ///   country OR Remote Config `is_russian`): the Pro / watch-ad sheet
  ///   ([show]), since App Store payments are often not possible for them.
  /// - Everyone else: straight to the Pro screen; continues only if they
  ///   bought or restored Pro there.
  static Future<bool> requestAccess(
    BuildContext context,
    TemplateModel tutorial,
  ) async {
    final access = TutorialAccessService.instance;
    if (!access.isLocked(tutorial)) return true;
    if (StoreRegionService.instance.isRussianUser) return show(context, tutorial);

    AnalyticsService.instance.logEvent(
      name: 'tutorial_locked_tap',
      parameters: {'tutorial_id': tutorial.id, 'flow': 'paywall'},
    );
    await PremiumScreen.show(context);
    if (PremiumCacheService.cachedIsPro) {
      access.setPro(true);
      return true;
    }
    return !access.isLocked(tutorial);
  }

  /// Pro / watch-ad sheet (Russian users).
  static Future<bool> show(BuildContext context, TemplateModel tutorial) {
    final access = TutorialAccessService.instance;
    return ProUnlockSheet.show(
      context,
      ProUnlockSheet(
        feature: 'tutorial',
        analyticsParams: {'tutorial_id': tutorial.id, 'flow': 'ad_sheet'},
        title: context.tr('tutLockedTitle'),
        subject: tutorial.getLocalizedName(context),
        subtitle: context.tr('tutLockedSubtitle', {
          'count': '${access.lockedCatalogCount}',
        }),
        adLabel: context.tr('tutWatchAdUnlock'),
        adNotFinishedMessage: context.tr('tutAdNotFinished'),
        onAdReward: () => access.unlock(tutorial.id),
      ),
    );
  }
}

/// Lock badge for tutorial cards (same as [ProLockBadge]).
class TutorialLockBadge extends ProLockBadge {
  const TutorialLockBadge({super.key});
}
