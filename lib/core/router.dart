import 'package:go_router/go_router.dart';

import '../features/conflicts/conflict_page.dart';
import '../features/job_detail/job_detail_page.dart';
import '../features/jobs/jobs_page.dart';
import '../features/outbox/sync_page.dart';

GoRouter buildRouter({String initialLocation = '/'}) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => const JobsPage(),
      routes: [
        GoRoute(
          path: 'job/:id',
          builder: (_, s) => JobDetailPage(jobId: s.pathParameters['id']!),
          routes: [
            GoRoute(
              path: 'conflict',
              builder: (_, s) => ConflictPage(jobId: s.pathParameters['id']!),
            ),
          ],
        ),
        GoRoute(path: 'sync', builder: (_, _) => const SyncPage()),
      ],
    ),
  ],
);
