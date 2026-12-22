import 'package:field_sync/testing.dart';

/// What the network simulator can do, with labels for the UI.
enum NetworkMode {
  online('Online', NetworkCondition.online, Duration(milliseconds: 240)),
  flaky('Flaky', NetworkCondition.flaky, Duration(milliseconds: 750)),
  offline('Offline', NetworkCondition.offline, Duration.zero);

  const NetworkMode(this.label, this.condition, this.latency);
  final String label;
  final NetworkCondition condition;
  final Duration latency;
}
