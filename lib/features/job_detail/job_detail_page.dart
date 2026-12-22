import 'package:field_log_demo/field_log_demo.dart';
import 'package:field_sync/field_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/job.dart';
import '../../providers.dart';
import '../../widgets/sync_widgets.dart';
import '../jobs/jobs_page.dart';
import 'field_inputs.dart';
import 'signature_pad.dart';

class JobDetailPage extends ConsumerWidget {
  const JobDetailPage({super.key, required this.jobId});
  final String jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final job = ref.watch(jobProvider(jobId)).value;
    if (job == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final repo = ref.read(jobRepositoryProvider);
    void save(Fields changes) => repo.update(job.id, changes);
    final now = ref.watch(clockProvider)();
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(job.id),
        actions: [const NetworkChip(), const SizedBox(width: 12)],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
        children: [
          const OfflineBanner(),
          if (job.syncState == SyncState.conflict) _ConflictBanner(job),
          _HeaderCard(
            job: job,
            now: now,
            onStatus: (s) => save({'status': s.wire}),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Text(
                'Checklist',
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                '${job.answeredCount} of ${job.checklist.length} done',
                style: text.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final item in job.checklist)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ChecklistTile(job: job, item: item, save: save),
            ),
          const SizedBox(height: 10),
          Text(
            'Notes',
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          SavingTextField(
            value: job.notes,
            hint: 'Anything the office should know',
            maxLines: 4,
            onSave: (v) => save({'notes': v.isEmpty ? null : v}),
          ),
          const SizedBox(height: 20),
          _SignatureSection(job: job),
          if (job.gps != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.my_location_rounded, size: 16),
                const SizedBox(width: 6),
                Text('Completed at ${job.gps}', style: text.bodySmall),
              ],
            ),
          ],
        ],
      ),
      bottomNavigationBar: job.status == JobStatus.done
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  icon: const Icon(Icons.task_alt_rounded),
                  label: const Text('Complete job'),
                  onPressed: () => _complete(context, ref, job),
                ),
              ),
            ),
    );
  }

  Future<void> _complete(BuildContext context, WidgetRef ref, Job job) async {
    final gps = await ref.read(locationServiceProvider).current();
    await ref.read(jobRepositoryProvider).update(job.id, {
      'status': JobStatus.done.wire,
      'completedAt': ref.read(clockProvider)().toUtc().toIso8601String(),
      'gps': ?gps,
    });
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Job completed. Saved on this phone, it will sync on its own.',
        ),
      ),
    );
    context.go('/');
  }
}

class _ConflictBanner extends StatelessWidget {
  const _ConflictBanner(this.job);
  final Job job;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
    decoration: BoxDecoration(
      color: StatusColors.conflict.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: StatusColors.conflict.withValues(alpha: 0.4)),
    ),
    child: Row(
      children: [
        const Icon(Icons.call_split_rounded, color: StatusColors.conflict),
        const SizedBox(width: 10),
        const Expanded(
          child: Text(
            'Someone else changed this job while you were offline. '
            'Your edits are safe, pick what to keep.',
          ),
        ),
        TextButton(
          onPressed: () => context.go('/job/${job.id}/conflict'),
          child: const Text('Review'),
        ),
      ],
    ),
  );
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.job,
    required this.now,
    required this.onStatus,
  });
  final Job job;
  final DateTime now;
  final ValueChanged<JobStatus> onStatus;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    Widget line(IconData icon, String value) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: scheme.outline),
          const SizedBox(width: 8),
          Expanded(child: Text(value, style: text.bodyMedium)),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    job.title,
                    style: text.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SyncBadge(job.syncState),
              ],
            ),
            const SizedBox(height: 4),
            line(Icons.apartment_rounded, '${job.customer} · ${job.site}'),
            line(Icons.place_outlined, job.address),
            line(Icons.schedule_rounded, jobWhen(job, now)),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<JobStatus>(
                showSelectedIcon: false,
                segments: [
                  for (final s in JobStatus.values)
                    ButtonSegment(value: s, label: Text(s.label)),
                ],
                selected: {job.status},
                onSelectionChanged: (s) => onStatus(s.first),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChecklistTile extends ConsumerWidget {
  const _ChecklistTile({
    required this.job,
    required this.item,
    required this.save,
  });
  final Job job;
  final ChecklistItem item;
  final void Function(Fields) save;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = job.answer(item);
    final text = Theme.of(context).textTheme;
    final Widget input = switch (item.type) {
      ItemType.yesNo => YesNoField(
        value: value as bool?,
        onChanged: (v) => save({item.field: v}),
      ),
      ItemType.number => SavingTextField(
        value: value == null ? '' : '$value',
        hint: '0',
        number: true,
        onSave: (v) => save({item.field: num.tryParse(v)}),
      ),
      ItemType.photo => _PhotoRow(job: job, item: item),
      _ => SavingTextField(
        value: value as String? ?? '',
        hint: 'Type here',
        maxLines: 3,
        onSave: (v) => save({item.field: v.isEmpty ? null : v}),
      ),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(item.label, style: text.titleSmall)),
                if (value != null && !(value is List && value.isEmpty))
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: StatusColors.synced,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            input,
          ],
        ),
      ),
    );
  }
}

class _PhotoRow extends ConsumerWidget {
  const _PhotoRow({required this.job, required this.item});
  final Job job;
  final ChecklistItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = (job.answer(item) as List? ?? const []).cast<String>();
    final waiting = {
      for (final q in ref.watch(queueProvider).value ?? const <QueueItem>[])
        ?q.fileId: q,
    };
    final files = ref.watch(fileStoreProvider);
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 84,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final id in ids)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image(
                      image: files.image(id),
                      width: 84,
                      height: 84,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: 84,
                        height: 84,
                        color: scheme.surfaceContainerHighest,
                        child: const Icon(Icons.image_outlined),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: CircleAvatar(
                      radius: 11,
                      backgroundColor: Colors.black54,
                      child: Icon(
                        waiting[id]?.hasFailed == false
                            ? Icons.cloud_upload_rounded
                            : waiting[id] != null
                            ? Icons.error_outline_rounded
                            : Icons.cloud_done_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () async {
              final bytes = await ref.read(photoSourceProvider).take();
              if (bytes == null) return;
              await ref
                  .read(jobRepositoryProvider)
                  .addFile(job.id, bytes, field: item.field);
            },
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_a_photo_outlined, color: scheme.primary),
                  const SizedBox(height: 4),
                  Text(
                    'Add',
                    style: TextStyle(color: scheme.primary, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SignatureSection extends ConsumerWidget {
  const _SignatureSection({required this.job});
  final Job job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final sig = job.signature;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Customer signature',
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (sig != null)
          Container(
            height: 110,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Image(
              image: ref.watch(fileStoreProvider).image(sig),
              errorBuilder: (_, _, _) => const Center(child: Text('Signed')),
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.draw_rounded),
          label: Text(sig == null ? 'Add signature' : 'Sign again'),
          onPressed: () async {
            final png = await showSignaturePad(context);
            if (png == null) return;
            await ref
                .read(jobRepositoryProvider)
                .addFile(
                  job.id,
                  png,
                  field: 'signature',
                  append: false,
                  ext: 'png',
                );
          },
        ),
      ],
    );
  }
}
