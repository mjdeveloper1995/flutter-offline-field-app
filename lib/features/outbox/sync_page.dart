import 'package:field_sync/field_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/database.dart';
import '../../data/job.dart';
import '../../providers.dart';
import '../../sync/network_mode.dart';
import '../../widgets/sync_widgets.dart';

/// The outbox, upload queue and sync log: everything the engine is doing.
class SyncPage extends ConsumerWidget {
  const SyncPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(queueProvider).value ?? const <QueueItem>[];
    final outbox = [
      for (final item in queue)
        if (item.fileId == null) item,
    ];
    final pendingUploads = [
      for (final item in queue)
        if (item.fileId != null) item,
    ];
    final files = {
      for (final f in ref.watch(filesProvider).value ?? const <FileRow>[])
        f.id: f,
    };
    final log = ref.watch(syncLogProvider).value ?? const <SyncLogRow>[];
    final jobs = {
      for (final j in ref.watch(jobsProvider).value ?? const <Job>[]) j.id: j,
    };
    final status = ref.watch(syncControllerProvider);
    final mode = ref.watch(networkModeProvider);
    final now = ref.watch(clockProvider)();
    final text = Theme.of(context).textTheme;
    final lastSyncAt =
        status.lastCompletedAt ??
        log.where((l) => l.message.startsWith('Sync done')).firstOrNull?.at;
    final doneUploads = files.values.where((f) => f.uploaded).length;
    final hasFailed = queue.any((item) => item.hasFailed);

    Widget section(String title, [Widget? trailing]) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Row(
        children: [
          Text(
            title,
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sync'),
        leading: BackButton(onPressed: () => context.go('/')),
        actions: const [NetworkChip(), SizedBox(width: 12)],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          const OfflineBanner(),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        outbox.isEmpty && pendingUploads.isEmpty
                            ? Icons.cloud_done_rounded
                            : Icons.cloud_upload_rounded,
                        color: outbox.isEmpty && pendingUploads.isEmpty
                            ? StatusColors.synced
                            : StatusColors.pending,
                        size: 32,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              outbox.isEmpty && pendingUploads.isEmpty
                                  ? 'Everything is synced'
                                  : '${outbox.length} ${outbox.length == 1 ? 'job' : 'jobs'} and '
                                        '${pendingUploads.length} '
                                        '${pendingUploads.length == 1 ? 'file' : 'files'} waiting',
                              style: text.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              lastSyncAt == null
                                  ? 'Not synced yet'
                                  : 'Last synced ${ago(lastSyncAt, now)}',
                              style: text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed:
                              status.isSyncing || mode == NetworkMode.offline
                              ? null
                              : () => ref
                                    .read(syncControllerProvider.notifier)
                                    .syncNow(),
                          icon: const Icon(Icons.sync_rounded),
                          label: Text(
                            status.isSyncing ? 'Syncing…' : 'Sync now',
                          ),
                        ),
                      ),
                      if (hasFailed) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                ref.read(fieldSyncProvider).retryFailed(),
                            icon: const Icon(Icons.replay_rounded),
                            label: const Text('Retry failed'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          section('Outbox', Text('${outbox.length}', style: text.labelLarge)),
          if (outbox.isEmpty)
            const _Empty('No local changes waiting.')
          else
            for (final o in outbox)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    onTap: () => context.go('/job/${o.ref.id}'),
                    leading: _StateDot(
                      jobs[o.ref.id]?.conflict != null
                          ? StatusColors.conflict
                          : o.hasFailed
                          ? StatusColors.failed
                          : StatusColors.pending,
                    ),
                    title: Text(jobs[o.ref.id]?.title ?? o.ref.id),
                    subtitle: Text(
                      jobs[o.ref.id]?.conflict != null
                          ? '${o.ref.id} · waiting for you to resolve a conflict'
                          : o.hasFailed
                          ? '${o.ref.id} · failed ${o.attempts}x: ${o.lastError}'
                          : o.attempts == 0
                          ? '${o.ref.id} · ready to send'
                          : '${o.ref.id} · try ${o.attempts + 1} ${inDuration(o.nextAttemptAt, now)}'
                                '${o.lastError == null ? '' : ' · ${o.lastError}'}',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                  ),
                ),
              ),
          section(
            'Photos and signatures',
            Text('$doneUploads uploaded', style: text.labelLarge),
          ),
          if (pendingUploads.isEmpty)
            const _Empty('No files waiting.')
          else
            for (final u in pendingUploads)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: Icon(
                      u.fileId!.endsWith('.png')
                          ? Icons.draw_rounded
                          : Icons.photo_outlined,
                    ),
                    title: Text(
                      '${u.fileId!.endsWith('.png') ? 'Signature' : 'Photo'} · '
                      '${((files[u.fileId]?.bytes ?? 0) / 1024).toStringAsFixed(0)} KB',
                    ),
                    subtitle: Text(
                      u.attempts == 0
                          ? '${u.ref.id} · ready to upload'
                          : '${u.ref.id} · try ${u.attempts + 1} ${inDuration(u.nextAttemptAt, now)}',
                    ),
                  ),
                ),
              ),
          section('Activity'),
          if (log.isEmpty)
            const _Empty('Nothing yet.')
          else
            Card(
              child: Column(
                children: [
                  for (final entry in log.take(12))
                    ListTile(
                      dense: true,
                      leading: Icon(
                        switch (entry.level) {
                          'ok' => Icons.check_circle_outline_rounded,
                          'warn' => Icons.warning_amber_rounded,
                          'error' => Icons.error_outline_rounded,
                          _ => Icons.info_outline_rounded,
                        },
                        size: 20,
                        color: switch (entry.level) {
                          'ok' => StatusColors.synced,
                          'warn' => StatusColors.pending,
                          'error' => StatusColors.failed,
                          _ => Theme.of(context).colorScheme.primary,
                        },
                      ),
                      title: Text(entry.message),
                      trailing: Text(
                        timeOfDay(entry.at),
                        style: text.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _StateDot extends StatelessWidget {
  const _StateDot(this.color);
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
    child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
  );
}
