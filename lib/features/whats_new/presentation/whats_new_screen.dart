import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/services/analytics_service.dart';
import '../data/whats_new_service.dart';

/// One page of the "What's new" carousel.
class WhatsNewPage {
  final IconData icon;
  final List<Color> colors;
  final String titleKey;
  final String bodyKey;

  const WhatsNewPage({
    required this.icon,
    required this.colors,
    required this.titleKey,
    required this.bodyKey,
  });
}

/// Full-screen "What's new" pages with progress bars, a close button and
/// Next / Got it, like FlipaClip's post-update carousel.
class WhatsNewScreen extends StatefulWidget {
  const WhatsNewScreen({super.key, this.pages = defaultPages});

  final List<WhatsNewPage> pages;

  /// Features of [WhatsNewService.releaseId].
  static const List<WhatsNewPage> defaultPages = [
    WhatsNewPage(
      icon: Icons.aspect_ratio_rounded,
      colors: [Color(0xFFFF9318), Color(0xFFFF5E28)],
      titleKey: 'whatsNewCanvasTitle',
      bodyKey: 'whatsNewCanvasBody',
    ),
    WhatsNewPage(
      icon: Icons.timelapse_rounded,
      colors: [Color(0xFF6366F1), Color(0xFFA855F7)],
      titleKey: 'whatsNewTimelapseTitle',
      bodyKey: 'whatsNewTimelapseBody',
    ),
    WhatsNewPage(
      icon: Icons.draw_rounded,
      colors: [Color(0xFF14B8A6), Color(0xFF06B6D4)],
      titleKey: 'whatsNewStylusTitle',
      bodyKey: 'whatsNewStylusBody',
    ),
  ];

  /// Shows the pages if [WhatsNewService.shouldShow]. Safe to call on every
  /// home-screen launch.
  static Future<void> maybeShow(BuildContext context) async {
    if (!await WhatsNewService.shouldShow()) return;
    if (!context.mounted) return;
    await WhatsNewService.markShown();
    if (!context.mounted) return;
    // ignore: discarded_futures
    AnalyticsService.instance.logEvent(name: 'whats_new_shown');
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const WhatsNewScreen(),
      ),
    );
  }

  @override
  State<WhatsNewScreen> createState() => _WhatsNewScreenState();
}

class _WhatsNewScreenState extends State<WhatsNewScreen> {
  final PageController _controller = PageController();
  int _index = 0;

  bool get _isLast => _index == widget.pages.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    HapticFeedback.selectionClick();
    if (_isLast) {
      Navigator.of(context).maybePop();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F9),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 20, 0),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('whats_new_close'),
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(
                        color: Color(0xFF1F2937),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close_rounded,
                          color: Colors.white, size: 19),
                    ),
                  ),
                  const SizedBox(width: 8),
                  for (int i = 0; i < widget.pages.length; i++)
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        height: 5,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: i <= _index
                              ? const Color(0xFFFF9318)
                              : const Color(0xFFD9DCE1),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: widget.pages.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) => _PageBody(page: widget.pages[i]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
              child: SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  key: const Key('whats_new_next'),
                  onPressed: _next,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF9318),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  child: Text(
                    context.tr(_isLast ? 'whatsNewDone' : 'whatsNewNext'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PageBody extends StatelessWidget {
  const _PageBody({required this.page});

  final WhatsNewPage page;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: page.colors.first.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              context.tr('whatsNewBadge'),
              style: TextStyle(
                color: page.colors.first,
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            context.tr(page.titleKey),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF111827),
              fontSize: 28,
              fontWeight: FontWeight.w900,
              height: 1.15,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            context.tr(page.bodyKey),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF6B7280),
              fontSize: 16,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 36),
          Container(
            width: 190,
            height: 190,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: page.colors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: page.colors.last.withValues(alpha: 0.30),
                  blurRadius: 30,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Icon(page.icon, color: Colors.white, size: 92),
          ),
        ],
      ),
    );
  }
}
