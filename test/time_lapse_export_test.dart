import 'package:dummy/features/editor/services/movie_export_service.dart';
import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:dummy/package_code/src/paint_contents/layer_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

List<PaintContent> _strokes(int n) => <PaintContent>[
      for (int i = 0; i < n; i++)
        SimpleLine.data(
          startPoint: Offset.zero,
          endPoint: Offset(10.0 + i, 10),
          paint: Paint()..color = Colors.black,
        ),
    ];

DrawingController _frame(List<int> perLayer, {bool guideFirst = false}) {
  final DrawingController c = DrawingController();
  c.layers
    ..clear()
    ..addAll(<LayerData>[
      if (guideFirst)
        LayerData(id: 'g', isGuide: true, history: _strokes(4), currentIndex: 4),
      for (int i = 0; i < perLayer.length; i++)
        LayerData(id: 'l$i', history: _strokes(perLayer[i]), currentIndex: perLayer[i]),
    ]);
  return c;
}

void main() {
  test('steps reveal layers bottom to top and end on the full drawing', () {
    final steps = MovieExportService.timeLapseLayerSteps(<int>[3, 2], 5);
    expect(steps, <List<int>>[
      <int>[1, 0],
      <int>[2, 0],
      <int>[3, 0],
      <int>[3, 1],
      <int>[3, 2],
    ]);
  });

  test('long drawings are sampled down to the limit', () {
    final steps = MovieExportService.timeLapseLayerSteps(<int>[100], 4);
    expect(steps.map((s) => s.single).toList(), <int>[25, 50, 75, 100]);
    expect(MovieExportService.timeLapseLayerSteps(<int>[0, 0], 4), <List<int>>[
      <int>[0, 0],
    ]);
  });

  test('jobs: blank start, drawing steps, hold, then playback; guides untouched', () {
    final DrawingController a = _frame(<int>[2], guideFirst: true);
    final DrawingController b = _frame(<int>[1]);
    final jobs = MovieExportService.buildTimeLapseJobs(<DrawingController>[a, b], 12);

    // blank + 2 steps + 5 holds for a, 1 step + 5 holds for b, 2x2 playback.
    expect(jobs.length, 1 + 2 + 5 + 1 + 5 + 4);
    expect(jobs.first.layers!.map((l) => l.currentIndex).toList(), <int>[4, 0],
        reason: 'guide layer keeps its state, drawing starts empty');
    expect(jobs[1].layers![1].currentIndex, 1);
    expect(jobs[2].layers![1].currentIndex, 2);
    expect(jobs[3].layers, isNull);
    expect(identical(jobs[1].layers![1].history, a.layers[1].history), isTrue,
        reason: 'history is shared, never copied');
    expect(a.layers[1].currentIndex, 2, reason: 'the real project is not changed');
    expect(jobs.skip(jobs.length - 4).map((j) => j.canvas).toList(), <DrawingController>[a, a, b, b]);
  });
}
