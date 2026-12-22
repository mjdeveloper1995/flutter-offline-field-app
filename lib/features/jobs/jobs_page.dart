import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/job.dart';
import '../../providers.dart';
import '../../widgets/sync_widgets.dart';
import 'job_card.dart';

class JobsPage extends ConsumerWidget {
  const JobsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs = ref.watch(jobsProvider);
    final now = ref.watch(clockProvider)();
    final waiting =
        ref.watch(queueProvider).value?.where((q) => q.fileId == null).length ??
        0;
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 20,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'FieldLog',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                DateFormat('EEEE, d MMMM').format(now),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            const NetworkChip(),
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'Sync',
              onPressed: () => context.go('/sync'),
              icon: Badge(
                isLabelVisible: waiting > 0,
                label: Text('$waiting'),
                child: const Icon(Icons.sync_rounded),
              ),
            ),
            const SizedBox(width: 8),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Today'),
              Tab(text: 'Upcoming'),
              Tab(text: 'Done'),
            ],
          ),
        ),
        body: jobs.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (all) {
            final open = all.where((j) => j.status != JobStatus.done);
            final todayJobs = [
              for (final j in all)
                if (!j.scheduledAt.isBefore(today) &&
                    j.scheduledAt.isBefore(tomorrow))
                  j,
            ];
            final lists = [
              [
                for (final j in open)
                  if (j.scheduledAt.isBefore(tomorrow)) j,
              ],
              [
                for (final j in open)
                  if (!j.scheduledAt.isBefore(tomorrow)) j,
              ],
              [
                for (final j in all.reversed)
                  if (j.status == JobStatus.done) j,
              ],
            ];
            return Column(
              children: [
                const OfflineBanner(),
                Expanded(
                  child: TabBarView(
                    children: [
                      for (final (i, list) in lists.indexed)
                        _JobList(
                          jobs: list,
                          header: i == 0 ? _TodaySummary(todayJobs) : null,
                          now: now,
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _JobList extends StatelessWidget {
  const _JobList({required this.jobs, required this.now, this.header});
  final List<Job> jobs;
  final DateTime now;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        ?header,
        if (jobs.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 64),
            child: Center(child: Text('Nothing here')),
          ),
        for (final job in jobs)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: JobCard(job: job, now: now),
          ),
      ],
    );
  }
}

class _TodaySummary extends StatelessWidget {
  const _TodaySummary(this.jobs);
  final List<Job> jobs;

  @override
  Widget build(BuildContext context) {
    final done = jobs.where((j) => j.status == JobStatus.done).length;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xFF0F766E), Color(0xFF155E75)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$done of ${jobs.length} jobs done today',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: jobs.isEmpty ? 0 : done / jobs.length,
              minHeight: 8,
              backgroundColor: Colors.white24,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Works with zero network. Edits sync when you\'re back online.',
            style: TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}

String jobWhen(Job job, DateTime now) =>
    '${dayLabel(job.scheduledAt, now)}, ${timeOfDay(job.scheduledAt)}';
