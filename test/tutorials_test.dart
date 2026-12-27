import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/localization/translations/translations.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/features/templates/domain/template_model.dart';
import 'package:dummy/features/templates/data/tutorials_data.dart';
import 'package:dummy/features/templates/data/tutorial_project_builder.dart';
import 'package:dummy/features/templates/presentation/screens/template_detail_screen.dart';
import 'package:dummy/features/templates/presentation/screens/templates_screen.dart';
import 'package:dummy/package_code/src/paint_contents/paint_content_decoder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Tutorials Catalog Tests', () {
    test(
      'Tutorial definitions contain all 9 categories and 3 difficulty levels',
      () {
        expect(TutorialsData.definitions.length, 74);

        final ids = TutorialsData.definitions.map((t) => t.id).toSet();
        expect(ids.length, TutorialsData.definitions.length);

        final beginnerLessons = TutorialsData.definitions
            .where((t) => t.difficulty == TutorialDifficulty.beginner)
            .toList();
        final intermediateLessons = TutorialsData.definitions
            .where((t) => t.difficulty == TutorialDifficulty.intermediate)
            .toList();
        final advancedLessons = TutorialsData.definitions
            .where((t) => t.difficulty == TutorialDifficulty.advanced)
            .toList();

        expect(beginnerLessons.isNotEmpty, isTrue);
        expect(intermediateLessons.isNotEmpty, isTrue);
        expect(advancedLessons.length, 17);

        int countCat(String cat) =>
            TutorialsData.definitions.where((t) => t.category == cat).length;

        expect(countCat(TutorialsData.categoryAnimationBasics), 12);
        expect(countCat(TutorialsData.categoryThe12Principles), 10);
        expect(countCat(TutorialsData.categoryCharacterAndLocomotion), 6);
        expect(countCat(TutorialsData.categoryAnimalsAndCreatures), 6);
        expect(countCat(TutorialsData.categoryExpressionsAndActing), 6);
        expect(countCat(TutorialsData.categoryStickmanAndAction), 6);
        expect(countCat(TutorialsData.categoryVFXAndElements), 7);
        expect(countCat(TutorialsData.categoryCreativeAndMotion), 8);
        expect(countCat(TutorialsData.categoryMasterPractice), 13);

        final masterCatLessons = TutorialsData.definitions
            .where((t) => t.category == TutorialsData.categoryMasterPractice)
            .toList();
        expect(
          masterCatLessons.every(
            (t) => t.difficulty == TutorialDifficulty.advanced,
          ),
          isTrue,
          reason: 'Every lesson in Master Practice must be Master difficulty',
        );
      },
    );

    test(
      'TutorialProjectBuilder builds decodable vector artwork for all 74 lessons',
      () {
        final generatedTitles = <String>{};

        for (final def in TutorialsData.definitions) {
          final project = TutorialProjectBuilder.buildProjectForTutorial(
            def.id,
            def.name,
            def.frameCount,
          );
          expect(project['projectName'], def.name);
          expect(project['fps'], 12);
          final canvases = project['canvases'] as List;
          expect(
            canvases.length,
            def.frameCount,
            reason: 'Frame count for ${def.id} should match definition',
          );

          for (final dynamic rawCanvas in canvases) {
            final canvasMap = rawCanvas as Map<String, dynamic>;
            final layers = canvasMap['layers'] as List;
            expect(layers.length, 1);
            expect(layers[0]['id'], 'layer_0');
            expect(canvasMap['activeLayerId'], 'layer_0');
            final history = layers[0]['history'] as List;
            expect(
              history.isNotEmpty,
              isTrue,
              reason: '${def.id} must not have empty frames',
            );

            for (final dynamic item in history) {
              final itemMap = item as Map<String, dynamic>;
              final String type = itemMap['type'] as String;
              if (type == 'SmoothLine') {
                expect(
                  (itemMap['points'] as List).length,
                  greaterThanOrEqualTo(2),
                  reason: '${def.id} SmoothLine must have >= 2 points',
                );
              }
              expect(
                decodePaintContent(type, itemMap),
                isNotNull,
                reason: '${def.id} item type $type failed to decode',
              );
            }
          }

          generatedTitles.add(def.name);
        }

        expect(generatedTitles.length, TutorialsData.definitions.length);
      },
    );

    test(
      'loadAllTutorials attaches coach tips, tools, keyFrames and all 15 translations',
      () async {
        final all = await TutorialsData.loadAllTutorials();
        expect(all.length, TutorialsData.definitions.length);

        for (final t in all) {
          expect(
            t.animatorsTip.isNotEmpty,
            isTrue,
            reason: 'Missing coach tip for ${t.id}',
          );
          expect(
            t.recommendedTools.isNotEmpty,
            isTrue,
            reason: 'Missing tools for ${t.id}',
          );
          expect(
            t.keyFrameNumbers.isNotEmpty,
            isTrue,
            reason: 'Missing key frames for ${t.id}',
          );
          for (final int kf in t.keyFrameNumbers) {
            expect(
              kf,
              inInclusiveRange(1, t.frameCount),
              reason: 'Invalid keyFrame $kf in ${t.id}',
            );
          }

          for (final entry in allTranslations.entries) {
            expect(
              entry.value.containsKey('tut_${t.id}_name'),
              isTrue,
              reason: '${entry.key} missing tut_${t.id}_name',
            );
            expect(
              entry.value.containsKey('tut_${t.id}_desc'),
              isTrue,
              reason: '${entry.key} missing tut_${t.id}_desc',
            );
          }
        }
      },
    );

    test('TemplateModel copyWith and getters work properly', () {
      final projectState = TutorialProjectBuilder.buildBouncingBallProject();

      final model = TemplateModel(
        id: 'bouncing_ball',
        name: 'Bouncing Ball',
        description: 'The classic first animation exercise',
        category: 'Animation Basics',
        difficulty: TutorialDifficulty.beginner,
        folder: 'bouncy_ball',
        extension: '.webp',
        frameCount: 12,
        frameAssets: const ['assets/templates/bouncy_ball/b1.webp'],
        isInProgress: true,
        isCompleted: true,
        projectState: projectState,
        animatorsTip: 'Cluster near apex',
        recommendedTools: const ['Onion Skin'],
        keyFrameNumbers: const [1, 6],
      );

      expect(model.previewAsset, 'assets/templates/bouncy_ball/b1.webp');
      expect(model.difficulty.label, 'Beginner');
      expect(model.getCanvasForFrame(0), isNotNull);
      expect(model.getCanvasForFrame(99), isNull);

      final updated = model.copyWith(
        difficulty: TutorialDifficulty.advanced,
        frameCount: 24,
      );

      expect(updated.difficulty.label, 'Advanced');
      expect(updated.frameCount, 24);
      expect(updated.id, 'bouncing_ball');
      expect(updated.animatorsTip, 'Cluster near apex');
    });

    testWidgets(
      'TemplatesScreen renders all 9 categories and filters by Master',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: TemplatesScreen(repository: ProjectRepository()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('74 Tutorials Available'), findsOneWidget);
        expect(find.textContaining('Animals & Creatures'), findsOneWidget);
        expect(find.textContaining('Stickman & Action'), findsOneWidget);

        await tester.tap(find.text('🔴 Master'));
        await tester.pump();

        expect(find.text('17 Tutorials Available'), findsOneWidget);
      },
    );

    testWidgets(
      'TemplateDetailScreen hides coach tip, shows KEY badge and Onion Skin toggle',
      (tester) async {
        final all = await TutorialsData.loadAllTutorials();
        final lesson = all.firstWhere((t) => t.id == 'stickman_backflip');

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: TemplateDetailScreen(
              repository: ProjectRepository(),
              template: lesson,
            ),
          ),
        );
        await tester.pump();

        // The Animator's Coach Tip card is intentionally hidden on lesson pages.
        expect(find.text("Animator's Coach Tip"), findsNothing);
        expect(find.text('KEY'), findsWidgets);

        // Toggle Onion Skin preview without errors
        await tester.tap(find.byIcon(Icons.layers_rounded).first);
        await tester.pump();
      },
    );
  });
}
