import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/features/templates/data/tutorial_access_service.dart';
import 'package:dummy/features/templates/data/tutorials_data.dart';
import 'package:dummy/features/templates/domain/template_model.dart';
import 'package:dummy/features/templates/presentation/screens/template_detail_screen.dart';
import 'package:dummy/features/templates/presentation/widgets/tutorial_unlock_sheet.dart';
import 'package:dummy/services/addHelper/ad_maniget.dart';
import 'package:dummy/features/premium/data/store_region_service.dart';
import 'package:dummy/features/premium/presentation/screens/premium_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// iOS-only Pro lock for tutorials: "free to start, Pro to master".
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final access = TutorialAccessService.instance;

  TemplateModel tutorial(String id) {
    final def = TutorialsData.definitions.firstWhere((d) => d.id == id);
    return TemplateModel(
      id: def.id,
      name: def.name,
      category: def.category,
      difficulty: def.difficulty,
      frameCount: def.frameCount,
    );
  }

  /// First Medium/Master tutorial that is not the first of its category.
  String firstLockedId() => TutorialsData.definitions
      .firstWhere((d) => !TutorialAccessService.freeTutorialIds.contains(d.id))
      .id;

  setUp(() {
    TutorialAccessService.debugPlatformLocksOverride = true; // act as iOS
    access.resetForTest();
    StoreRegionService.instance.resetForTest(); // country unknown
    RemoteConfigService.instance.setTestValues(tutorialLockEnabled: true);
    AdManager.isProUser = false;
  });

  tearDown(() {
    TutorialAccessService.debugPlatformLocksOverride = null;
    StoreRegionService.instance.resetForTest();
    RemoteConfigService.instance.resetTestValues();
  });

  group('Which tutorials are free', () {
    test('every Beginner tutorial is free', () {
      for (final d in TutorialsData.definitions) {
        if (d.difficulty == TutorialDifficulty.beginner) {
          expect(access.isLockedId(d.id), isFalse, reason: d.id);
        }
      }
    });

    test('the first tutorial of every category is free', () {
      final seen = <String>{};
      for (final d in TutorialsData.definitions) {
        if (seen.add(d.category)) {
          expect(access.isLockedId(d.id), isFalse, reason: '${d.category}: ${d.id}');
        }
      }
    });

    test('the other Medium/Master tutorials are locked', () {
      final locked = TutorialsData.definitions.where((d) => access.isLockedId(d.id)).toList();
      final free = TutorialsData.definitions.length - locked.length;
      // ignore: avoid_print
      print('free=$free locked=${locked.length} of ${TutorialsData.definitions.length}');
      expect(locked, isNotEmpty);
      expect(locked.every((d) => d.difficulty != TutorialDifficulty.beginner), isTrue);
      expect(access.lockedCatalogCount, locked.length);
    });
  });

  group('When nothing is locked', () {
    test('Android (not iOS)', () {
      TutorialAccessService.debugPlatformLocksOverride = false;
      expect(access.isLockedId(firstLockedId()), isFalse);
    });

    test('Pro users', () {
      access.resetForTest(isPro: true);
      expect(access.isLockedId(firstLockedId()), isFalse);
    });

    test('Remote Config tutorial_lock_enabled = false', () {
      RemoteConfigService.instance.setTestValues(tutorialLockEnabled: false);
      expect(access.isLockedId(firstLockedId()), isFalse);
    });

    test('a tutorial unlocked by ad stays unlocked', () {
      final id = firstLockedId();
      access.resetForTest(unlocked: {id});
      expect(access.isLockedId(id), isFalse);
    });
  });

  test('tutorials already started before the update stay unlocked', () async {
    final id = firstLockedId();
    final name = TutorialsData.definitions.firstWhere((d) => d.id == id).name;
    expect(access.isLockedId(id), isTrue);
    await access.unlockStartedFromProjectTitles(['My drawing', ' $name ']);
    expect(access.isLockedId(id), isFalse);
  });

  group('Screens', () {
    Widget app(Widget home) => ProviderScope(
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: home,
          ),
        );

    /// A button that calls [TutorialUnlockSheet.requestAccess].
    Widget requestButton(TemplateModel t, void Function(bool) onResult) => Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async =>
                  onResult(await TutorialUnlockSheet.requestAccess(context, t)),
              child: const Text('open'),
            ),
          ),
        );

    testWidgets('locked lesson (non-Russian): goes straight to the Pro screen', (tester) async {
      RemoteConfigService.instance.setTestValues(isRussian: false, tutorialLockEnabled: true);
      final t = tutorial(firstLockedId());
      bool? result;
      await tester.pumpWidget(app(requestButton(t, (r) => result = r)));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(PremiumScreen), findsOneWidget);
      expect(find.text('Pro Lesson'), findsNothing, reason: 'no ad sheet');

      // Close the Pro screen without buying: does not continue, stays locked.
      Navigator.of(tester.element(find.byType(PremiumScreen))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(result, isFalse);
      expect(access.isLocked(t), isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('locked lesson (Russian user): Pro / watch-ad sheet', (tester) async {
      RemoteConfigService.instance.setTestValues(isRussian: true, tutorialLockEnabled: true);
      final t = tutorial(firstLockedId());
      await tester.pumpWidget(app(requestButton(t, (_) {})));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(PremiumScreen), findsNothing);
      expect(find.text('Pro Lesson'), findsOneWidget);
      expect(find.text('Watch Ad to Unlock'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Russian App Store account (VPN, is_russian false): ad sheet', (tester) async {
      RemoteConfigService.instance.setTestValues(isRussian: false, tutorialLockEnabled: true);
      StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
      final t = tutorial(firstLockedId());
      await tester.pumpWidget(app(requestButton(t, (_) {})));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(PremiumScreen), findsNothing);
      expect(find.text('Watch Ad to Unlock'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('non-Russian App Store account: Pro screen', (tester) async {
      RemoteConfigService.instance.setTestValues(isRussian: false, tutorialLockEnabled: true);
      StoreRegionService.instance.resetForTest(storeCountry: 'USA');
      final t = tutorial(firstLockedId());
      await tester.pumpWidget(app(requestButton(t, (_) {})));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(PremiumScreen), findsOneWidget);
      expect(find.text('Watch Ad to Unlock'), findsNothing);
      Navigator.of(tester.element(find.byType(PremiumScreen))).pop();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('unlocked lesson: continues without any screen', (tester) async {
      final t = tutorial(TutorialsData.definitions.first.id);
      bool? result;
      await tester.pumpWidget(app(requestButton(t, (r) => result = r)));
      await tester.tap(find.text('open'));
      await tester.pump();
      expect(result, isTrue);
      expect(find.byType(PremiumScreen), findsNothing);
    });

    /// Lets real async work (the unlock file write) finish. Never pump
    /// inside runAsync: that deadlocks the test.
    Future<void> settleUntil(WidgetTester tester, bool Function() done) async {
      for (int i = 0; i < 60 && !done(); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('locked lesson shows "Unlock to Start", free lesson does not', (tester) async {
      final locked = tutorial(firstLockedId());
      await tester.pumpWidget(app(TemplateDetailScreen(repository: ProjectRepository(), template: locked)));
      await tester.pump();
      expect(find.text('Unlock to Start'), findsOneWidget);

      await tester.pumpWidget(app(TemplateDetailScreen(
        repository: ProjectRepository(),
        template: tutorial(TutorialsData.definitions.first.id),
      )));
      await tester.pump();
      expect(find.text('Unlock to Start'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Russian ad sheet offers Pro and ad; no ad available unlocks anyway', (tester) async {
      RemoteConfigService.instance.setTestValues(
        isShowAds: false,
        isRussian: true,
        tutorialLockEnabled: true,
      );
      final t = tutorial(firstLockedId());
      bool? result;
      await tester.pumpWidget(app(Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            onPressed: () async => result = await TutorialUnlockSheet.show(context, t),
            child: const Text('open'),
          ),
        ),
      )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Pro Lesson'), findsOneWidget);
      expect(find.text('Unlock All with Pro'), findsOneWidget);
      expect(find.text('Watch Ad to Unlock'), findsOneWidget);
      expect(
        find.text('Get all ${access.lockedCatalogCount} Pro lessons with Clipax Pro, '
            'or watch a short ad to unlock this one forever.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Watch Ad to Unlock'));
      await settleUntil(tester, () => result != null);
      await tester.pumpAndSettle();

      expect(result, isTrue);
      expect(access.isLocked(t), isFalse);
      expect(find.text('Pro Lesson'), findsNothing, reason: 'sheet closed');
    });

    testWidgets('lock badge only on locked cards', (tester) async {
      await tester.pumpWidget(app(const Scaffold(body: TutorialLockBadge())));
      expect(find.text('PRO'), findsOneWidget);
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
    });
  });
}
