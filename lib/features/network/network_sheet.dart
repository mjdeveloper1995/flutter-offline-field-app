import 'package:field_log_demo/field_log_demo.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers.dart';
import '../../sync/network_mode.dart';

Future<void> showNetworkSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const NetworkSheet(),
    );

/// Lets you break the network on purpose, and play the "other person"
/// editing the same job, to watch the sync engine work.
class NetworkSheet extends ConsumerWidget {
  const NetworkSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(networkModeProvider);
    final demo = ref.watch(isDemoProvider);
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Network simulator', style: text.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Make the connection as bad as a basement or a lift, and watch '
              'nothing get lost.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<NetworkMode>(
                segments: const [
                  ButtonSegment(
                    value: NetworkMode.online,
                    icon: Icon(Icons.wifi_rounded),
                    label: Text('Online'),
                  ),
                  ButtonSegment(
                    value: NetworkMode.flaky,
                    icon: Icon(Icons.network_check_rounded),
                    label: Text('Flaky'),
                  ),
                  ButtonSegment(
                    value: NetworkMode.offline,
                    icon: Icon(Icons.wifi_off_rounded),
                    label: Text('Offline'),
                  ),
                ],
                selected: {mode},
                onSelectionChanged: (s) =>
                    ref.read(networkModeProvider.notifier).set(s.first),
              ),
            ),
            const SizedBox(height: 8),
            Text(switch (mode) {
              NetworkMode.online => 'Normal network with a little latency.',
              NetworkMode.flaky =>
                'Slow, and 40% of requests fail. Some fail after the server '
                    'already saved them, so the response is lost.',
              NetworkMode.offline => 'Every request fails right away.',
            }, style: text.bodySmall),
            if (demo) ...[
              const Divider(height: 32),
              Text('Play the other person', style: text.titleMedium),
              const SizedBox(height: 8),
              _TeammateAction(
                icon: Icons.support_agent_rounded,
                title: 'Office adds a note to JOB-1042',
                subtitle: 'Touches a different field, so it merges on its own',
                changes: const {'notes': 'Office: security has the roof key.'},
              ),
              _TeammateAction(
                icon: Icons.group_rounded,
                title: 'Teammate answers "Output at noon" on JOB-1042',
                subtitle: 'Answer it yourself too, with a different value, to get a conflict',
                changes: const {
                  'a.output_kw': 38.5,
                  'a.remarks': 'Checked by Ravi.',
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TeammateAction extends ConsumerWidget {
  const _TeammateAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.changes,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Map<String, Object?> changes;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(title),
    subtitle: Text(subtitle),
    onTap: () {
      ref.read(demoServerProvider).edit(jobsCollection, 'JOB-1042', changes);
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Changed on the server. It arrives on the next sync.'),
        ),
      );
    },
  );
}
