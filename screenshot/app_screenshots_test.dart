// Renders the real app screens with demo data into docs/screenshots/.
//
//   flutter test screenshot --update-goldens
//
// Not part of the normal test run (it lives outside test/).
import 'dart:io';

import 'package:field_log/providers.dart';
import 'package:field_log/sync/network_mode.dart';
import 'package:field_log_demo/field_log_demo.dart';
import 'package:field_sync/field_sync.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/helpers/app_harness.dart';

const _phone = Size(390, 844);

Future<void> _loadFonts() async {
  final flutterRoot =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final fonts = '$flutterRoot/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());

  final roboto = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'Bold', 'Black']) {
    roboto.addFont(read('$fonts/Roboto-$w.ttf'));
  }
  await roboto.load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(read('$fonts/MaterialIcons-Regular.otf'))).load();
}

void main() {
  late AppHarness h;
  final solar = File('screenshot/assets/solar.jpg').readAsBytesSync();
  final tag = File('screenshot/assets/tag.jpg').readAsBytesSync();

  setUpAll(_loadFonts);

  setUp(() => h = AppHarness(now: DateTime(2026, 12, 14, 10, 40)));

  Future<void> run(WidgetTester tester, Future<void> Function() body) async {
    await tester.runAsync(body);
  }

  Future<void> pump(
    WidgetTester tester,
    String location, {
    ThemeMode theme = ThemeMode.light,
  }) async {
    tester.view
      ..physicalSize = _phone * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await h.pump(tester, location: location, themeMode: theme);
    // Decode photos for real so they show up in the golden.
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        final image = (element.widget as Image).image;
        await precacheImage(image, element);
      }
    });
    await h.settle(tester);
  }

  Future<void> shoot(String name) => expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('../docs/screenshots/$name.png'),
  );

  /// The morning so far: two jobs worked on, one of them offline.
  Future<void> morning(WidgetTester tester) => run(tester, () async {
    final repo = h.container.read(jobRepositoryProvider);
    await h.sync();
    await repo.update('JOB-1042', {'a.inverter_ok': true, 'a.output_kw': 41.2});
    await repo.addFile('JOB-1042', solar, field: 'a.roof_photo');
    await h.sync();
    h.now = h.now.add(const Duration(minutes: 20));
    h.mode = NetworkMode.offline;
    await repo.update('JOB-1043', {
      'status': 'in_progress',
      'a.pressure_ok': true,
    });
    await repo.addFile('JOB-1043', tag, field: 'a.tag_photo');
    await repo.update('JOB-1042', {'a.remarks': 'Two panels need cleaning.'});
    await h.sync();
  });

  testWidgets('01 jobs', (tester) async {
    await morning(tester);
    h.mode = NetworkMode.online;
    await pump(tester, '/');
    await shoot('01_jobs');
    await h.dispose(tester);
  });

  testWidgets('02 checklist offline', (tester) async {
    await morning(tester);
    await pump(tester, '/job/JOB-1042');
    await shoot('02_checklist_offline');
    await h.dispose(tester);
  });

  testWidgets('03 sync queue on a flaky network', (tester) async {
    await morning(tester);
    await run(tester, () async {
      final db = h.db;
      h.mode = NetworkMode.flaky;
      await h.store.transaction(() async {
        for (final row in await h.store.getPendingRecords()) {
          if (row.ref.id != 'JOB-1043') continue;
          await h.store.putRecord(
            StoredRecord(
              ref: row.ref,
              version: row.version,
              base: row.base,
              local: row.local,
              pending: PendingPush(
                order: row.pending!.order,
                attempts: 2,
                lastError: 'Request timed out',
                nextAttemptAt: h.now.add(const Duration(seconds: 18)),
              ),
            ),
          );
        }
        for (final file in await h.store.getFiles()) {
          await h.store.putFile(
            StoredFile(
              id: file.id,
              ref: file.ref,
              order: file.order,
              attempts: 1,
              lastError: 'Connection lost, no response',
              nextAttemptAt: h.now.add(const Duration(seconds: 6)),
            ),
          );
        }
      });
      final t = h.now;
      await db.log(
        'ok',
        'Sync done: uploaded 1, pushed 1, pulled 0',
        t.subtract(const Duration(minutes: 19)),
      );
      await db.log(
        'info',
        'JOB-1042: merged server changes automatically',
        t.subtract(const Duration(minutes: 3)),
      );
      await db.log(
        'warn',
        'JOB-1043: Connection reset, response lost, retry #1 scheduled',
        t.subtract(const Duration(seconds: 50)),
      );
      await db.log(
        'warn',
        'JOB-1043: Request timed out, retry #2 scheduled',
        t.subtract(const Duration(seconds: 12)),
      );
    });
    h.container.read(syncControllerProvider);
    await pump(tester, '/sync');
    await shoot('03_sync_queue');
    await h.dispose(tester);
  });

  testWidgets('04 conflict', (tester) async {
    await morning(tester);
    await run(tester, () async {
      h.server.edit(jobsCollection, 'JOB-1042', {
        'a.remarks': 'Inverter firmware updated remotely.',
        'notes': 'Office: security has the roof key.',
      });
      h.mode = NetworkMode.online;
      await h.sync();
    });
    await pump(tester, '/job/JOB-1042/conflict');
    await shoot('04_conflict');
    await h.dispose(tester);
  });

  testWidgets('05 dark offline', (tester) async {
    await morning(tester);
    await pump(tester, '/', theme: ThemeMode.dark);
    await shoot('05_jobs_dark_offline');
    await h.dispose(tester);
  });

  testWidgets('06 network sheet', (tester) async {
    await morning(tester);
    h.mode = NetworkMode.flaky;
    await pump(tester, '/');
    await tester.tap(find.text('Flaky'));
    await h.settle(tester);
    await shoot('06_network_sheet');
    await h.dispose(tester);
  });
}
