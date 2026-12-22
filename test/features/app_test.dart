import 'package:field_log/data/job.dart';
import 'package:field_log/sync/network_mode.dart';
import 'package:field_log_demo/field_log_demo.dart';
import 'package:field_sync/field_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:field_log/providers.dart';

import '../helpers/app_harness.dart';

void main() {
  late AppHarness h;

  setUp(() => h = AppHarness());

  testWidgets('jobs list shows today\'s jobs after the first sync', (
    tester,
  ) async {
    await tester.runAsync(h.sync);
    await h.pump(tester);
    expect(find.text('FieldLog'), findsOneWidget);
    expect(find.text('Rooftop solar inspection'), findsWidgets);
    expect(find.text('Fire safety audit'), findsOneWidget);
    expect(find.textContaining('of 4 jobs done today'), findsOneWidget);
    await h.dispose(tester);
  });

  testWidgets('offline banner shows how many changes are waiting', (
    tester,
  ) async {
    await tester.runAsync(h.sync);
    h.mode = NetworkMode.offline;
    await tester.runAsync(
      () => h.container.read(jobRepositoryProvider).update('JOB-1043', {
        'status': 'in_progress',
      }),
    );
    await h.pump(tester);
    expect(
      find.textContaining("You're offline. 1 change is saved"),
      findsOneWidget,
    );
    expect(find.text('Offline'), findsOneWidget);
    await h.dispose(tester);
  });

  testWidgets('answering a checklist item saves it locally and queues it', (
    tester,
  ) async {
    await tester.runAsync(h.sync);
    await h.pump(tester, location: '/job/JOB-1043');
    expect(find.text('Fire safety audit'), findsOneWidget);

    await tester.tap(find.text('Yes').first);
    await h.settle(tester);

    final job = await tester.runAsync(
      () => h.container.read(jobRepositoryProvider).getJob('JOB-1043'),
    );
    expect(job!.fields['a.pressure_ok'], true);
    expect(job.syncState, SyncState.pending);
    expect(find.text('Waiting to sync'), findsOneWidget);
    await h.dispose(tester);
  });

  testWidgets('conflict banner opens the review screen and resolves', (
    tester,
  ) async {
    await tester.runAsync(h.sync);
    h.mode = NetworkMode.offline;
    final repo = h.container.read(jobRepositoryProvider);
    await tester.runAsync(() => repo.update('JOB-1042', {'a.output_kw': 41.2}));
    h.server.edit(jobsCollection, 'JOB-1042', {
      'a.output_kw': 38.5,
      'notes': 'Office note',
    });
    h.mode = NetworkMode.online;
    await tester.runAsync(h.sync);

    await h.pump(tester, location: '/job/JOB-1042');
    expect(find.text('Needs review'), findsOneWidget);
    await tester.tap(find.text('Review'));
    await h.settle(tester);

    expect(find.text('Output at noon (kW)'), findsOneWidget);
    expect(find.text('41.2'), findsOneWidget);
    expect(find.text('38.5'), findsOneWidget);
    expect(find.textContaining('merged on its own'), findsOneWidget);

    await tester.tap(find.text('38.5'));
    await h.settle(tester);
    await tester.tap(find.text('Save and sync'));
    await h.settle(tester);

    final job = await tester.runAsync(() => repo.getJob('JOB-1042'));
    expect(job!.fields['a.output_kw'], 38.5);
    expect(job.fields['notes'], 'Office note');
    expect(job.syncState, SyncState.synced);
    await h.dispose(tester);
  });

  testWidgets('sync screen lists what is waiting to be sent', (tester) async {
    await tester.runAsync(h.sync);
    h.mode = NetworkMode.offline;
    final repo = h.container.read(jobRepositoryProvider);
    await tester.runAsync(() => repo.update('JOB-1044', {'status': 'done'}));
    await tester.runAsync(h.sync);

    await h.pump(tester, location: '/sync');
    expect(find.text('Lift maintenance'), findsOneWidget);
    // Offline is not a failed attempt, so it is still ready to go.
    expect(find.textContaining('ready to send'), findsOneWidget);
    expect(find.textContaining('1 job and 0 files waiting'), findsOneWidget);
    await h.dispose(tester);
  });

  testWidgets('adding a photo works offline and queues an upload', (
    tester,
  ) async {
    await tester.runAsync(h.sync);
    h.mode = NetworkMode.offline;
    h.photos.next = tinyPng;
    await h.pump(tester, location: '/job/JOB-1043');

    await tester.scrollUntilVisible(
      find.text('Add'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Add'));
    await h.settle(tester);

    final files = await tester.runAsync(h.store.getFiles);
    expect(files!.single.ref.id, 'JOB-1043');
    expect(find.byIcon(Icons.cloud_upload_rounded), findsWidgets);
    await h.dispose(tester);
  });

  testWidgets('a job deleted by the office can be kept', (tester) async {
    await tester.runAsync(h.sync);
    final repo = h.container.read(jobRepositoryProvider);
    await tester.runAsync(() => repo.update('JOB-1044', {'status': 'done'}));
    h.server.delete(jobsCollection, 'JOB-1044');
    await tester.runAsync(h.sync);

    await h.pump(tester, location: '/job/JOB-1044/conflict');
    await tester.tap(find.text('Keep the job'));
    await h.settle(tester);
    await h.settle(tester);

    expect(find.text('Waiting to sync'), findsOneWidget);
    final job = await tester.runAsync(() => repo.getJob('JOB-1044'));
    expect(job!.conflict, isNull);
    expect(job.status, JobStatus.done);
    await h.dispose(tester);
  });

  testWidgets('network sheet switches mode', (tester) async {
    await tester.runAsync(h.sync);
    await h.pump(tester);
    await tester.tap(find.text('Online'));
    await h.settle(tester);
    expect(find.text('Network simulator'), findsOneWidget);
    await tester.tap(find.text('Flaky'));
    await h.settle(tester);
    expect(h.container.read(networkModeProvider), NetworkMode.flaky);
    await h.dispose(tester);
  });
}
