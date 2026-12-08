import 'package:flutter_test/flutter_test.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/projects/data/project_repository.dart';

/// Regression for "the app freezes when I rotate the drawing": every pointer
/// move used to rebuild the editor AND re-render the frame snapshot. Live
/// sticker updates must now rebuild at most once per frame and refresh the
/// snapshot only after the gesture pauses.
void main() {
  testWidgets('many moves in one frame cause one rebuild, then one snapshot', (tester) async {
    final controller = EditorController(repository: ProjectRepository());
    int notifications = 0;
    controller.addListener(() => notifications++);

    for (int i = 0; i < 50; i++) {
      controller.updateActiveStickerLive();
    }
    expect(notifications, 0, reason: 'nothing synchronous per pointer event');

    await tester.pump();
    expect(notifications, 1, reason: 'one rebuild for the whole frame');

    await tester.pump(const Duration(milliseconds: 100));
    expect(notifications, 1, reason: 'snapshot waits for the gesture to pause');

    await tester.pump(const Duration(milliseconds: 60));
    expect(notifications, 2, reason: 'debounced snapshot ran once');

    await tester.pump(const Duration(milliseconds: 500));
    expect(notifications, 2);
    controller.dispose();
  });

  testWidgets('gesture end snapshot cancels the pending debounced one', (tester) async {
    final controller = EditorController(repository: ProjectRepository());
    controller.updateActiveStickerLive();
    await tester.pump();

    int notifications = 0;
    controller.addListener(() => notifications++);
    controller.updateSnapshot(); // what onUpdateEnd does
    expect(notifications, 1);

    await tester.pump(const Duration(milliseconds: 500));
    expect(notifications, 1, reason: 'no extra snapshot after gesture end');
    controller.dispose();
  });

  testWidgets('dispose during a gesture does not fire timers later', (tester) async {
    final controller = EditorController(repository: ProjectRepository());
    controller.updateActiveStickerLive();
    controller.dispose();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
  });
}
