import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/job.dart';
import '../features/network/network_sheet.dart';
import '../providers.dart';
import '../sync/network_simulator.dart';

class SyncBadge extends StatelessWidget {
  const SyncBadge(this.state, {super.key, this.compact = false});
  final SyncState state;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = switch (state) {
      SyncState.synced => (
        Icons.cloud_done_rounded,
        StatusColors.synced,
        'Synced',
      ),
      SyncState.pending => (
        Icons.cloud_upload_rounded,
        StatusColors.pending,
        'Waiting to sync',
      ),
      SyncState.failed => (
        Icons.cloud_off_rounded,
        StatusColors.failed,
        'Sync failed',
      ),
      SyncState.conflict => (
        Icons.call_split_rounded,
        StatusColors.conflict,
        'Needs review',
      ),
    };
    if (compact) {
      return Tooltip(
        message: label,
        child: Icon(icon, size: 20, color: color),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

/// Network mode pill in the app bar. Tap to open the simulator.
class NetworkChip extends ConsumerWidget {
  const NetworkChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(networkModeProvider);
    final syncing = ref.watch(syncControllerProvider.select((s) => s.syncing));
    final (icon, color) = switch (mode) {
      NetworkMode.online => (Icons.wifi_rounded, StatusColors.synced),
      NetworkMode.flaky => (Icons.network_check_rounded, StatusColors.pending),
      NetworkMode.offline => (Icons.wifi_off_rounded, StatusColors.failed),
    };
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => showNetworkSheet(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (syncing && mode != NetworkMode.offline)
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: color),
              )
            else
              Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(
              mode.label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown at the top while offline, so the user knows their work is safe.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(networkModeProvider);
    final pending = ref.watch(outboxProvider).value?.length ?? 0;
    final uploads =
        ref
            .watch(uploadsProvider)
            .value
            ?.where((u) => u.state != 'done')
            .length ??
        0;
    if (mode != NetworkMode.offline) return const SizedBox.shrink();
    final waiting = pending + uploads;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: Colors.white, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              waiting == 0
                  ? "You're offline. Keep working, everything saves on this phone."
                  : "You're offline. $waiting ${waiting == 1 ? 'change is' : 'changes are'} "
                        'saved on this phone and will sync when you\'re back.',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
