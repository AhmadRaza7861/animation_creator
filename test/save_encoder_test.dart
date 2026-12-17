import 'dart:convert';
import 'dart:math';

import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// The project save encoder writes numbers and plain strings straight into
/// 64 KB blocks (to stop GC-driven ANRs). Its output must stay byte-for-byte
/// identical to `utf8.encode(jsonEncode(x))`, or saved projects would change.
Future<void> expectSameAsJsonEncode(Object? value) async {
  final expected = utf8.encode(jsonEncode(value));
  final actual = await ProjectRepository.encodeJsonUtf8YieldingForTest(
    value,
    sliceBudget: const Duration(milliseconds: 1),
  );
  expect(actual, equals(expected));
}

void main() {
  test('tricky strings: escapes, control chars, unicode, emoji, DEL', () async {
    await expectSameAsJsonEncode(<String, dynamic>{
      '': '',
      'quote"key': 'say "hi"',
      'back\\slash': r'C:\path\to',
      'nl': 'line1\nline2\r\ttab\b\f',
      'ctrl': String.fromCharCodes(List.generate(32, (i) => i)),
      'del': 'a\u007Fb',
      'slash': 'a/b</script>',
      'русский': 'Привет мир',
      'arabic': 'مرحبا',
      'emoji': '🎨✏️👍🏽',
      'cjk': '動畫',
      'lone': 'x\uD800y',
    });
  });

  test('numbers: ints, negatives, big values, doubles, -0.0', () async {
    await expectSameAsJsonEncode(<dynamic>[
      0, 1, 9, 10, -1, -9, -10, 4294967295, -4294967296,
      9007199254740991, -9223372036854775808, 9223372036854775807,
      0.0, -0.0, 0.1, 1.5, -2.25, 1e21, 1e-7, 123456789.123, double.minPositive,
      double.maxFinite, 3.141592653589793,
    ]);
  });

  test('null, bools, empty containers, deep nesting', () async {
    Object nested = <String, dynamic>{'v': null};
    for (var i = 0; i < 200; i++) {
      nested = <dynamic>[nested, <String, dynamic>{}, <dynamic>[], true, false];
    }
    await expectSameAsJsonEncode(nested);
  });

  test('large project spanning many 64 KB blocks', () async {
    final r = Random(7);
    final state = <String, dynamic>{
      'canvases': [
        for (var f = 0; f < 40; f++)
          {
            'layers': [
              {
                'history': [
                  for (var s = 0; s < 60; s++)
                    {
                      'type': s.isEven ? 'SimpleLine' : 'PencilLine',
                      'points': [
                        for (var p = 0; p < 40; p++)
                          {'dx': r.nextDouble() * 1000, 'dy': r.nextInt(2000)},
                      ],
                      'name': s % 7 == 0 ? 'Слой "$s"' : 'layer $s',
                    },
                ],
              },
            ],
          },
      ],
      'blob': base64Encode(List<int>.generate(200000, (i) => i % 251)),
    };
    final expected = utf8.encode(jsonEncode(state));
    expect(expected.length, greaterThan(5 * 64 * 1024));
    await expectSameAsJsonEncode(state);
  });

  test('objects with toJson are encoded like jsonEncode', () async {
    await expectSameAsJsonEncode(<String, dynamic>{
      'when': _Stamp(),
      'list': [_Stamp(), 1],
    });
  });

  test('NaN / Infinity still throw like jsonEncode', () async {
    for (final bad in [double.nan, double.infinity, double.negativeInfinity]) {
      expect(
        () => ProjectRepository.encodeJsonUtf8YieldingForTest({'x': bad}),
        throwsA(isA<JsonUnsupportedObjectError>()),
      );
    }
  });

  test('non-string map keys still throw', () async {
    expect(
      () => ProjectRepository.encodeJsonUtf8YieldingForTest({1: 'a'}),
      throwsA(isA<JsonUnsupportedObjectError>()),
    );
  });
}

class _Stamp {
  Map<String, dynamic> toJson() => {'t': 'ok', 'n': 3, 'u': 'ü'};
}
