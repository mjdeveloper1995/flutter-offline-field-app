import 'dart:math';
import 'dart:typed_data';

import 'package:field_sync/field_sync.dart';

import 'sync_api.dart';

enum NetworkMode {
  online('Online'),
  flaky('Flaky'),
  offline('Offline');

  const NetworkMode(this.label);
  final String label;
}

/// Wraps a [SyncApi] and makes the network as bad as you ask for.
///
/// Flaky mode adds latency and drops calls. Half of the drops happen
/// *after* the server already applied the request (the response is lost),
/// which is exactly the case idempotency keys are for.
class SimulatedNetworkApi implements SyncApi {
  SimulatedNetworkApi(
    this.inner, {
    required this.mode,
    Random? random,
    this.failureRate = 0.4,
    this.latency = true,
  }) : _random = random ?? Random();

  final SyncApi inner;
  final NetworkMode Function() mode;
  final double failureRate;
  final bool latency;
  final Random _random;

  Future<T> _through<T>(Future<T> Function() call) async {
    switch (mode()) {
      case NetworkMode.offline:
        throw const TransientSyncException('No network');
      case NetworkMode.online:
        if (latency) await _delay(120, 350);
        return call();
      case NetworkMode.flaky:
        if (latency) await _delay(300, 1200);
        if (_random.nextDouble() < failureRate) {
          if (_random.nextBool()) {
            throw const TransientSyncException('Request timed out');
          }
          await call();
          throw const TransientSyncException('Connection reset, response lost');
        }
        return call();
    }
  }

  Future<void> _delay(int minMs, int maxMs) => Future.delayed(
    Duration(milliseconds: minMs + _random.nextInt(maxMs - minMs)),
  );

  @override
  Future<PushResult> push(PushRequest request) =>
      _through(() => inner.push(request));

  @override
  Future<PullResponse> pull(int cursor) => _through(() => inner.pull(cursor));

  @override
  Future<void> uploadFile(String id, Uint8List bytes) =>
      _through(() => inner.uploadFile(id, bytes));
}
