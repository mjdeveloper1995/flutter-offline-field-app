import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/job.dart';
import '../../widgets/sync_widgets.dart';
import 'jobs_page.dart';

class JobCard extends StatelessWidget {
  const JobCard({super.key, required this.job, required this.now});
  final Job job;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final total = job.checklist.length;
    final answered = job.answeredCount;
    final priorityColor = switch (job.priority) {
      Priority.high => StatusColors.high,
      Priority.normal => StatusColors.normal,
      Priority.low => StatusColors.low,
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/job/${job.id}'),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: priorityColor),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            job.id,
                            style: text.labelMedium?.copyWith(
                              color: scheme.outline,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _StatusPill(job.status),
                          const Spacer(),
                          SyncBadge(job.syncState, compact: true),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        job.title,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${job.customer} · ${job.site}',
                        style: text.bodyMedium,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 16,
                            color: scheme.outline,
                          ),
                          const SizedBox(width: 4),
                          Text(jobWhen(job, now), style: text.bodySmall),
                          const SizedBox(width: 12),
                          Icon(
                            Icons.place_outlined,
                            size: 16,
                            color: scheme.outline,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              job.address.split(',').first,
                              style: text.bodySmall,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '$answered/$total',
                            style: text.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              value: total == 0 ? 0 : answered / total,
                              strokeWidth: 3,
                              backgroundColor: scheme.surfaceContainerHighest,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.status);
  final JobStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = switch (status) {
      JobStatus.todo => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      JobStatus.inProgress => (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      JobStatus.done => (
        StatusColors.synced.withValues(alpha: 0.16),
        StatusColors.synced,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: fg,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
