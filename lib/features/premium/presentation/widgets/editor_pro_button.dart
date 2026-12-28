import 'package:flutter/material.dart';

import '../../../../core/services/analytics_service.dart';
import '../../../templates/data/tutorial_access_service.dart';
import '../../data/premium_cache_service.dart';
import '../../data/pro_feature_gate.dart';
import '../screens/premium_screen.dart';

/// Small diamond button in the editor top bar that opens the Pro screen
/// (FlipaClip shows the same entry point in its editor). Visible only when
/// [ProFeatureGate.showEditorProButton] is true; disappears as soon as the
/// user becomes Pro.
class EditorProButton extends StatelessWidget {
  const EditorProButton({super.key});

  static const Key buttonKey = Key('editor_pro_button');

  Future<void> _open(BuildContext context) async {
    // ignore: discarded_futures
    AnalyticsService.instance.logEvent(
      name: 'editor_pro_button_tap',
      parameters: const {'flow': 'paywall'},
    );
    await PremiumScreen.show(context);
    if (PremiumCacheService.cachedIsPro) {
      TutorialAccessService.instance.setPro(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TutorialAccessService.instance,
      builder: (context, _) {
        if (!ProFeatureGate.showEditorProButton) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsetsDirectional.only(end: 6),
          child: Semantics(
            button: true,
            label: 'Clipax Pro',
            child: GestureDetector(
              key: buttonKey,
              onTap: () => _open(context),
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [Color(0xFFA855F7), Color(0xFFEC4899)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFEC4899).withValues(alpha: 0.30),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.diamond_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
