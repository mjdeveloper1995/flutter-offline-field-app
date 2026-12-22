import 'package:field_sync/field_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/job.dart';
import '../../providers.dart';

/// Side by side "on this phone" vs "on the server", one choice per field.
/// Fields that only one side changed were already merged and aren't shown.
class ConflictPage extends ConsumerStatefulWidget {
  const ConflictPage({super.key, required this.jobId});
  final String jobId;

  @override
  ConsumerState<ConflictPage> createState() => _ConflictPageState();
}

class _ConflictPageState extends ConsumerState<ConflictPage> {
  /// Fields where the user picked the server value.
  final _useServer = <String>{};

  @override
  Widget build(BuildContext context) {
    final job = ref.watch(jobProvider(widget.jobId)).value;
    final conflict = job?.conflict;
    final text = Theme.of(context).textTheme;

    if (job == null || conflict == null) {
      return Scaffold(
        appBar: AppBar(
          leading: BackButton(
            onPressed: () => context.go('/job/${widget.jobId}'),
          ),
        ),
        body: const Center(child: Text('No conflict here any more.')),
      );
    }

    if (conflict.isDeleteConflict) return _DeletedPage(job, conflict);

    final autoMerged = FieldPatch.between(
      conflict.base ?? const {},
      conflict.remote!,
    ).set.keys.where((k) => !conflict.fields.any((c) => c.field == k)).length;

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go('/job/${job.id}')),
        title: Text('Review ${job.id}'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Text(
            '${conflict.fields.length == 1 ? 'One field was' : '${conflict.fields.length} fields were'} '
            'changed both here and on the server. Pick which one to keep.',
            style: text.bodyLarge,
          ),
          if (autoMerged > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: StatusColors.synced,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '$autoMerged other ${autoMerged == 1 ? 'change' : 'changes'} '
                    'from the server merged on ${autoMerged == 1 ? 'its' : 'their'} own.',
                    style: text.bodySmall,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          for (final c in conflict.fields) ...[
            Text(
              fieldLabel(c.field, job),
              style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _Choice(
                    label: 'On this phone',
                    icon: Icons.smartphone_rounded,
                    value: fieldValue(c.field, c.local.value),
                    selected: !_useServer.contains(c.field),
                    onTap: () => setState(() => _useServer.remove(c.field)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Choice(
                    label: 'On the server',
                    icon: Icons.cloud_outlined,
                    value: fieldValue(c.field, c.remote.value),
                    selected: _useServer.contains(c.field),
                    onTap: () => setState(() => _useServer.add(c.field)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: () => setState(
                    () => _useServer.length == conflict.fields.length
                        ? _useServer.clear()
                        : _useServer.addAll(
                            conflict.fields.map((c) => c.field),
                          ),
                  ),
                  child: Text(
                    _useServer.length == conflict.fields.length
                        ? 'Keep all mine'
                        : 'Use all server',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: () => _save(conflict),
                  child: const Text('Save and sync'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save(RecordConflict conflict) async {
    try {
      await ref
          .read(jobRepositoryProvider)
          .resolveConflict(conflict, _useServer);
    } on StaleConflictException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The job just changed again. Check it once more.'),
        ),
      );
      return;
    }
    if (mounted) context.go('/job/${conflict.ref.id}');
  }
}

/// The office deleted a job that was edited on this phone.
class _DeletedPage extends ConsumerWidget {
  const _DeletedPage(this.job, this.conflict);
  final Job job;
  final RecordConflict conflict;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(
      leading: BackButton(onPressed: () => context.go('/job/${job.id}')),
      title: Text('Review ${job.id}'),
    ),
    body: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'The office deleted this job, but you changed it on this phone.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () async {
              await ref.read(fieldSyncProvider).keepLocal(conflict);
              if (context.mounted) context.go('/job/${job.id}');
            },
            child: const Text('Keep the job'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              await ref.read(fieldSyncProvider).keepRemote(conflict);
              if (context.mounted) context.go('/');
            },
            child: const Text('Delete it here too'),
          ),
        ],
      ),
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.icon,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final String value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(minHeight: 96),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primaryContainer
              : Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? scheme.primary : scheme.outline,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      color: selected ? scheme.primary : scheme.outline,
                    ),
                  ),
                ),
                if (selected)
                  Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: scheme.primary,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}
