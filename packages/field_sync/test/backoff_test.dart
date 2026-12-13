import 'dart:math';

import 'package:field_sync/field_sync.dart';
import 'package:test/test.dart';

void main() {
  final backoff = Backoff(
    base: const Duration(seconds: 2),
    cap: const Duration(seconds: 60),
    maxAttempts: 5,
    random: Random(7),
  );

  test('ceiling doubles each attempt', () {
    expect(backoff.ceilingFor(1), const Duration(seconds: 2));
    expect(backoff.ceilingFor(2), const Duration(seconds: 4));
    expect(backoff.ceilingFor(3), const Duration(seconds: 8));
  });

  test('ceiling never goes past the cap', () {
    expect(backoff.ceilingFor(10), const Duration(seconds: 60));
    expect(backoff.ceilingFor(1000), const Duration(seconds: 60));
  });

  test('delay is jittered between 10% and 100% of the ceiling', () {
    for (var attempt = 1; attempt <= 8; attempt++) {
      final ceiling = backoff.ceilingFor(attempt);
      for (var i = 0; i < 50; i++) {
        final d = backoff.delayFor(attempt);
        expect(d, lessThanOrEqualTo(ceiling));
        expect(
          d.inMilliseconds,
          greaterThanOrEqualTo(ceiling.inMilliseconds ~/ 10),
        );
      }
    }
  });

  test('delays are spread out, not all the same', () {
    final delays = {for (var i = 0; i < 20; i++) backoff.delayFor(4)};
    expect(delays.length, greaterThan(10));
  });

  test('is exhausted after maxAttempts', () {
    expect(backoff.isExhausted(4), isFalse);
    expect(backoff.isExhausted(5), isTrue);
  });
}
