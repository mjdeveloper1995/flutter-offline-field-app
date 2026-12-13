import 'dart:math';

/// Exponential backoff with "full jitter".
///
/// Attempt n waits a random time between 0 and min(cap, base * 2^n), so a
/// hundred phones coming back online at once don't all retry in the same
/// second.
class Backoff {
  Backoff({
    this.base = const Duration(seconds: 2),
    this.cap = const Duration(minutes: 5),
    this.maxAttempts = 8,
    Random? random,
  }) : _random = random ?? Random();

  final Duration base;
  final Duration cap;

  /// After this many failed attempts an item is parked as dead and waits
  /// for a manual retry.
  final int maxAttempts;
  final Random _random;

  /// Upper bound of the wait after [attempt] failures (1-based).
  Duration ceilingFor(int attempt) {
    final exp = min(attempt - 1, 30);
    final ms = base.inMilliseconds * pow(2, exp);
    return Duration(milliseconds: min(ms.toInt(), cap.inMilliseconds));
  }

  Duration delayFor(int attempt) {
    final ceiling = ceilingFor(attempt).inMilliseconds;
    // Never retry instantly: keep at least 10% of the ceiling.
    final floor = ceiling ~/ 10;
    return Duration(
      milliseconds: floor + _random.nextInt(max(1, ceiling - floor + 1)),
    );
  }

  bool isExhausted(int attempts) => attempts >= maxAttempts;
}
