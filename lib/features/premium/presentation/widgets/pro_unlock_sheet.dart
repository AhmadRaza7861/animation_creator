import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/services/analytics_service.dart';
import '../../../../services/addHelper/ad_maniget.dart';
import '../../../templates/data/tutorial_access_service.dart';
import '../../data/premium_cache_service.dart';
import '../screens/premium_screen.dart';

/// Shared "this is a Pro feature" bottom sheet (iOS free users).
///
/// Offers Clipax Pro (unlocks everything) or a rewarded ad. Resolves to true
/// when the user may continue: Pro bought/restored, the ad was watched, or
/// no ad was available (users are never left stuck).
class ProUnlockSheet extends StatefulWidget {
  /// Analytics name of the locked feature, e.g. `tutorial`, `auto_between`.
  final String feature;
  final Map<String, Object> analyticsParams;
  final String title;
  final String? subject;
  final String subtitle;
  final String adLabel;
  final String adNotFinishedMessage;

  /// Runs after a rewarded ad (or when no ad was available), before the sheet
  /// closes with true. E.g. persist a permanent tutorial unlock.
  final Future<void> Function()? onAdReward;

  const ProUnlockSheet({
    super.key,
    required this.feature,
    this.analyticsParams = const {},
    required this.title,
    this.subject,
    required this.subtitle,
    required this.adLabel,
    required this.adNotFinishedMessage,
    this.onAdReward,
  });

  static Future<bool> show(BuildContext context, ProUnlockSheet sheet) async {
    AnalyticsService.instance.logEvent(
      name: '${sheet.feature}_locked_tap',
      parameters: sheet.analyticsParams,
    );
    final bool? ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => sheet,
    );
    return ok ?? false;
  }

  @override
  State<ProUnlockSheet> createState() => _ProUnlockSheetState();
}

class _ProUnlockSheetState extends State<ProUnlockSheet> {
  static const Color _orangeLight = Color(0xFFFFB038);
  static const Color _orangeDeep = Color(0xFFFF5E28);

  bool _loadingAd = false;
  String? _message;

  Future<void> _openPro() async {
    HapticFeedback.lightImpact();
    AnalyticsService.instance.logEvent(
      name: '${widget.feature}_unlock_pro_tap',
      parameters: widget.analyticsParams,
    );
    await PremiumScreen.show(context);
    if (!mounted) return;
    // Pro may have been bought or restored on the paywall.
    if (PremiumCacheService.cachedIsPro) {
      TutorialAccessService.instance.setPro(true);
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _watchAd() async {
    if (_loadingAd) return;
    HapticFeedback.lightImpact();
    setState(() {
      _loadingAd = true;
      _message = null;
    });

    final RewardedUnlockResult result = await AdManager.showRewardedForUnlock();
    AnalyticsService.instance.logEvent(
      name: '${widget.feature}_unlock_ad_result',
      parameters: {...widget.analyticsParams, 'result': result.name},
    );
    if (!mounted) return;

    switch (result) {
      case RewardedUnlockResult.earned:
      // No ad to show (no fill / offline / ads off): never leave the user
      // stuck, unlock anyway.
      case RewardedUnlockResult.unavailable:
        await widget.onAdReward?.call();
        if (mounted) Navigator.of(context).pop(true);
        break;
      case RewardedUnlockResult.skipped:
        setState(() {
          _loadingAd = false;
          _message = widget.adNotFinishedMessage;
        });
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.of(context).padding.bottom;
    return Container(
      // Never taller than the screen; scrolls only with very large text.
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(22, 10, 22, 18 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [_orangeLight, ColorConstants.primary, _orangeDeep],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: ColorConstants.primary.withValues(alpha: 0.30),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(
                Icons.workspace_premium_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: ColorConstants.darkText,
                fontSize: 20,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.3,
              ),
            ),
            if (widget.subject != null) ...[
              const SizedBox(height: 4),
              Text(
                widget.subject!,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: ColorConstants.primary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              widget.subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: ColorConstants.mediumText,
                fontSize: 13.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 20),

            // Primary: Clipax Pro
            _GradientButton(
              label: context.tr('tutUnlockAllPro'),
              icon: Icons.workspace_premium_rounded,
              onTap: _loadingAd ? null : _openPro,
            ),
            const SizedBox(height: 10),

            // Secondary: rewarded ad
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton(
                onPressed: _loadingAd ? null : _watchAd,
                style: OutlinedButton.styleFrom(
                  foregroundColor: ColorConstants.darkText,
                  side: BorderSide(
                    color: ColorConstants.primary.withValues(alpha: 0.45),
                    width: 1.3,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _loadingAd
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: ColorConstants.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            context.tr('tutLoadingAd'),
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.play_circle_fill_rounded,
                            color: ColorConstants.primary,
                            size: 21,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              widget.adLabel,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: 10),
              Text(
                _message!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFDC2626),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GradientButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  const _GradientButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.55 : 1,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [
                Color(0xFFFFB038),
                ColorConstants.primary,
                Color(0xFFFF5E28),
              ],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            boxShadow: [
              BoxShadow(
                color: ColorConstants.primary.withValues(alpha: 0.28),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small orange "lock + PRO" badge for locked Pro content.
class ProLockBadge extends StatelessWidget {
  const ProLockBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(7),
        gradient: const LinearGradient(
          colors: [
            Color(0xFFFFB038),
            ColorConstants.primary,
            Color(0xFFFF5E28),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: ColorConstants.primary.withValues(alpha: 0.30),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_rounded, color: Colors.white, size: 10),
          const SizedBox(width: 3),
          Text(
            context.tr('proBadgeLabel'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 9,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}
