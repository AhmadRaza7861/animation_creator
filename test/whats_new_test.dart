import 'dart:io';

import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/core/utils/app_path_provider.dart';
import 'package:dummy/features/onboarding/data/onboarding_service.dart';
import 'package:dummy/features/whats_new/data/whats_new_service.dart';
import 'package:dummy/features/whats_new/presentation/whats_new_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// "What's new" pages after an update (like FlipaClip): once per release,
/// existing users only, never for brand-new users.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('whats_new');
    WhatsNewService.debugDirectoryOverride = dir;
    AppPathProvider.overrideDocumentsDirectory = dir;
    WhatsNewService.resetForTest();
    await OnboardingService.resetOnboarding();
  });

  tearDown(() async {
    await OnboardingService.resetOnboarding();
    WhatsNewService.debugDirectoryOverride = null;
    AppPathProvider.overrideDocumentsDirectory = null;
    RemoteConfigService.instance.resetTestValues();
    dir.deleteSync(recursive: true);
  });

  test('existing user who updated sees it once, then never again', () async {
    await OnboardingService.markOnboardingCompleted();
    expect(await WhatsNewService.shouldShow(), isTrue);
    await WhatsNewService.markShown();
    expect(await WhatsNewService.shouldShow(), isFalse, reason: 'same launch');
    WhatsNewService.resetForTest(); // next app launch
    expect(await WhatsNewService.shouldShow(), isFalse, reason: 'already seen');
  });

  test('user still in onboarding never sees it', () async {
    expect(await WhatsNewService.shouldShow(), isFalse);
  });

  test('new user: finishing onboarding marks the release as seen', () async {
    await OnboardingService.markOnboardingCompleted();
    await WhatsNewService.markSeen(); // what OnboardingScreen does
    expect(await WhatsNewService.shouldShow(), isFalse);
  });

  test('an older release seen before shows the new one', () async {
    await OnboardingService.markOnboardingCompleted();
    File('${dir.path}/whats_new.json').writeAsStringSync('{"seen":"old-release"}');
    expect(await WhatsNewService.shouldShow(), isTrue);
  });

  test('Remote Config can switch it off', () async {
    await OnboardingService.markOnboardingCompleted();
    RemoteConfigService.instance.setTestValues(whatsNewEnabled: false);
    expect(await WhatsNewService.shouldShow(), isFalse);
  });

  Widget app() => MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => WhatsNewScreen.maybeShow(context),
                child: const Text('home'),
              ),
            ),
          ),
        ),
      );

  testWidgets('Next walks the pages, Got it closes and it stays seen', (tester) async {
    await tester.runAsync(OnboardingService.markOnboardingCompleted);
    await tester.pumpWidget(app());
    await tester.tap(find.text('home'));
    for (int i = 0; i < 20 && find.byType(WhatsNewScreen).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();

    expect(find.text('Resize your canvas'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    await tester.tap(find.byKey(const Key('whats_new_next')));
    await tester.pumpAndSettle();
    expect(find.text('Time-lapse video'), findsOneWidget);
    await tester.tap(find.byKey(const Key('whats_new_next')));
    await tester.pumpAndSettle();
    expect(find.text('Stylus settings'), findsOneWidget);
    expect(find.text('Got it'), findsOneWidget);
    await tester.tap(find.byKey(const Key('whats_new_next')));
    await tester.pumpAndSettle();
    expect(find.byType(WhatsNewScreen), findsNothing);

    final String? seen = await tester.runAsync<String?>(WhatsNewService.lastSeenRelease);
    expect(seen, WhatsNewService.releaseId);
  });

  testWidgets('close button dismisses it', (tester) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [AppLocalizations.delegate],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => ElevatedButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const WhatsNewScreen()),
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('whats_new_close')));
    await tester.pumpAndSettle();
    expect(find.byType(WhatsNewScreen), findsNothing);
  });
}
