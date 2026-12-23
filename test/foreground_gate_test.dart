import 'package:dummy/core/utils/foreground_gate.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  AppLifecycleState? state;
  setUp(() {
    state = AppLifecycleState.resumed;
    ForegroundGate.debugStateOverride = () => state;
  });
  tearDown(() => ForegroundGate.debugStateOverride = null);

  test('foreground only when resumed (unknown counts as foreground)', () {
    expect(ForegroundGate.isForeground, isTrue);
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.detached,
    ]) {
      state = s;
      expect(ForegroundGate.isForeground, isFalse, reason: '$s');
    }
    state = null;
    expect(ForegroundGate.isForeground, isTrue);
  });

  test('waits while in background and continues on resume', () async {
    state = AppLifecycleState.paused;
    bool done = false;
    final f = ForegroundGate.waitUntilForeground(
      pollInterval: const Duration(milliseconds: 10),
    ).then((_) => done = true);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(done, isFalse, reason: 'no GPU work while in the background');
    state = AppLifecycleState.resumed;
    await f;
    expect(done, isTrue);
  });

  test('cancelling stops the wait (export cancelled while away)', () async {
    state = AppLifecycleState.paused;
    bool cancelled = false;
    final f = ForegroundGate.waitUntilForeground(
      isCancelled: () => cancelled,
      pollInterval: const Duration(milliseconds: 10),
    );
    cancelled = true;
    await f.timeout(const Duration(seconds: 1));
  });

  test('returns immediately in the foreground', () async {
    await ForegroundGate.waitUntilForeground()
        .timeout(const Duration(milliseconds: 50));
  });
}
