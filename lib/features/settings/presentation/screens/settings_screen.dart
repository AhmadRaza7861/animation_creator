import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_language.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/localization/locale_provider.dart';
import '../../../../core/widgets/app_back_button.dart';
import '../../../../core/services/stylus_prefs.dart';
import '../dialogs/rate_us_dialog.dart';
import '../dialogs/contact_us_dialog.dart';
import '../../../premium/domain/premium_state.dart';
import '../../../premium/presentation/providers/premium_provider.dart';
import '../../../premium/presentation/screens/premium_screen.dart';
import 'privacy_policy_screen.dart';
import 'terms_of_service_screen.dart';
import 'language_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  void _shareApp(BuildContext context) {
    final String storeUrl = (!kIsWeb && Platform.isIOS)
        ? 'https://apps.apple.com/app/id6824198526'
        : 'https://play.google.com/store/apps/details?id=com.flipbook.draw.animation';
    final String shareText =
        '🎨 Check out Clipax - Animation Creator! Draw frame-by-frame animations, use 110+ brushes, stickers, and export high-quality MP4/GIFs: $storeUrl';
    Share.share(
      shareText,
      subject: 'Clipax Animation Creator',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentLocale = ref.watch(localeProvider);
    final currentLang = AppLanguage.fromCode(currentLocale.languageCode);
    final premiumState = ref.watch(premiumProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FD),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.white,
        leading: const AppBackButton(),
        title: Text(
          context.tr('settingsTitle'),
          style: const TextStyle(
            color: ColorConstants.darkText,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // App Banner
            _buildAppHeaderCard(context),
            const SizedBox(height: 24),

            // Clipax Pro Section
            _buildSectionHeader(context.tr('proSectionTitle')),
            const SizedBox(height: 10),
            _buildCardGroup([
              _buildSettingsTile(
                icon: premiumState.isPro
                    ? Icons.verified_rounded
                    : Icons.workspace_premium_rounded,
                iconColor: premiumState.isPro
                    ? const Color(0xFF10B981)
                    : const Color(0xFFFF9318),
                title: premiumState.isPro
                    ? context.tr('proActiveTitle')
                    : context.tr('proUpgradeTitle'),
                subtitle: premiumState.isPro
                    ? context.tr('proActiveSubtitle')
                    : context.tr('proUpgradeSubtitle'),
                onTap: () => PremiumScreen.show(context),
              ),
              _buildDivider(),
              _buildSettingsTile(
                icon: Icons.restore_rounded,
                iconColor: const Color(0xFFF59E0B),
                title: context.tr('proRestorePurchases'),
                subtitle: context.tr('proRestoreSubtitle'),
                onTap: () async {
                  final outcome = await ref
                      .read(premiumProvider.notifier)
                      .restorePurchases();
                  if (!context.mounted) return;
                  final String msg = switch (outcome.status) {
                    PurchaseOutcomeStatus.success =>
                      context.tr('proRestoreSuccess'),
                    PurchaseOutcomeStatus.nothingToRestore =>
                      context.tr('proNothingToRestore'),
                    _ => outcome.message ?? context.tr('proRestoreFailed'),
                  };
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(msg)));
                },
              ),
            ]),
            const SizedBox(height: 24),

            // Section 0: General & Preferences
            _buildSectionHeader(context.tr('generalPreferences')),
            const SizedBox(height: 10),
            _buildCardGroup([
              _buildSettingsTile(
                icon: Icons.language_rounded,
                iconColor: const Color(0xFF6366F1),
                title: context.tr('language'),
                subtitle: '${currentLang.flagEmoji} ${currentLang.nativeName} (${currentLang.name})',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const LanguageScreen()),
                  );
                },
              ),
            ]),
            const SizedBox(height: 24),

            // Section: Stylus
            _buildSectionHeader(context.tr('stylusSection')),
            const SizedBox(height: 10),
            _buildCardGroup([
              _buildSwitchTile(
                key: const ValueKey('stylus_only_switch'),
                icon: Icons.draw_rounded,
                iconColor: const Color(0xFFFF9318),
                title: context.tr('stylusOnlyTitle'),
                subtitle: context.tr('stylusOnlySubtitle'),
                notifier: StylusPrefs.stylusOnly,
                onChanged: (v) => StylusPrefs.set(stylusOnly: v),
              ),
              _buildDivider(),
              _buildSwitchTile(
                key: const ValueKey('palm_rejection_switch'),
                icon: Icons.back_hand_outlined,
                iconColor: const Color(0xFF14B8A6),
                title: context.tr('palmRejectionTitle'),
                subtitle: context.tr('palmRejectionSubtitle'),
                notifier: StylusPrefs.palmRejection,
                onChanged: (v) => StylusPrefs.set(palmRejection: v),
              ),
              _buildDivider(),
              _buildSwitchTile(
                key: const ValueKey('stylus_eraser_switch'),
                icon: Icons.auto_fix_normal_rounded,
                iconColor: const Color(0xFFEF4444),
                title: context.tr('stylusEraserTitle'),
                subtitle: context.tr('stylusEraserSubtitle'),
                notifier: StylusPrefs.stylusEraser,
                onChanged: (v) => StylusPrefs.set(stylusEraser: v),
              ),
              _buildDivider(),
              _buildSwitchTile(
                key: const ValueKey('canvas_rotation_switch'),
                icon: Icons.screen_rotation_alt_rounded,
                iconColor: const Color(0xFF6366F1),
                title: context.tr('canvasRotationTitle'),
                subtitle: context.tr('canvasRotationSubtitle'),
                notifier: StylusPrefs.canvasRotation,
                onChanged: (v) => StylusPrefs.set(canvasRotation: v),
              ),
            ]),
            const SizedBox(height: 24),

            // Section 1: Support & Feedback
            _buildSectionHeader(context.tr('supportFeedback')),
            const SizedBox(height: 10),
            _buildCardGroup([
              _buildSettingsTile(
                icon: Icons.star_rounded,
                iconColor: const Color(0xFFFF9318),
                title: context.tr('rateUs'),
                subtitle: context.tr('rateUsSubtitle'),
                onTap: () => RateUsDialog.show(context),
              ),
              _buildDivider(),
              _buildSettingsTile(
                icon: Icons.mail_rounded,
                iconColor: const Color(0xFF3B82F6),
                title: context.tr('contactUs'),
                subtitle: context.tr('contactUsSubtitle'),
                onTap: () => ContactUsDialog.show(context),
              ),
              _buildDivider(),
              _buildSettingsTile(
                icon: Icons.share_rounded,
                iconColor: const Color(0xFF10B981),
                title: context.tr('shareClipax'),
                subtitle: context.tr('shareClipaxSubtitle'),
                onTap: () => _shareApp(context),
              ),
            ]),
            const SizedBox(height: 24),

            // Section 2: Legal & Privacy
            _buildSectionHeader(context.tr('legalPrivacy')),
            const SizedBox(height: 10),
            _buildCardGroup([
              _buildSettingsTile(
                icon: Icons.privacy_tip_rounded,
                iconColor: const Color(0xFF8B5CF6),
                title: context.tr('privacyPolicy'),
                subtitle: context.tr('privacyPolicySubtitle'),
                onTap: () async {
                  if (!kIsWeb && Platform.isIOS) {
                    final Uri privacyUri = Uri.parse(
                      'https://nextgenappsmaker.blogspot.com/p/privacy-policy-nextgen-apps-maker.html',
                    );
                    try {
                      final bool launched = await launchUrl(
                        privacyUri,
                        mode: LaunchMode.externalApplication,
                      );
                      if (!launched) {
                        await launchUrl(privacyUri);
                      }
                    } catch (e) {
                      debugPrint('Error launching iOS privacy policy URL: $e');
                    }
                  } else {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const PrivacyPolicyScreen()),
                    );
                  }
                },
              ),
              _buildDivider(),
              _buildSettingsTile(
                icon: Icons.description_rounded,
                iconColor: const Color(0xFFEC4899),
                title: context.tr('termsOfService'),
                subtitle: context.tr('termsOfServiceSubtitle'),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const TermsOfServiceScreen()),
                  );
                },
              ),
            ]),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildAppHeaderCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFFFF9318),
            Color(0xFFFF7A1A),
            Color(0xFFFF5E28),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF9318).withValues(alpha: 0.3),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(
              Icons.draw_rounded,
              color: ColorConstants.primary,
              size: 32,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Clipax Studio',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  context.tr('whereIdeasTurnIntoMotion'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4.0),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: ColorConstants.mediumText,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildCardGroup(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: children,
      ),
    );
  }

  Widget _buildDivider() {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 58,
      endIndent: 16,
      color: Colors.grey.shade100,
    );
  }

  Widget _buildSwitchTile({
    Key? key,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required ValueNotifier<bool> notifier,
    required ValueChanged<bool> onChanged,
  }) {
    return ValueListenableBuilder<bool>(
      valueListenable: notifier,
      builder: (context, value, _) => InkWell(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: ColorConstants.darkText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12, color: ColorConstants.mediumText),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                key: key,
                value: value,
                activeColor: ColorConstants.primary,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: ColorConstants.darkText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: ColorConstants.mediumText,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.black26, size: 22),
          ],
        ),
      ),
    );
  }
}
