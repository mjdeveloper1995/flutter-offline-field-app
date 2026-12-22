<div align="center">

# 📋 FieldLog

**An offline-first field inspection app in Flutter, built on [field_sync](https://pub.dev/packages/field_sync): outbox, retries, field-level merge and a conflict screen.**

[![CI](https://github.com/mjdeveloper1995/flutter-offline-field-app/actions/workflows/ci.yml/badge.svg)](https://github.com/mjdeveloper1995/flutter-offline-field-app/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.14-0175C2?logo=dart&logoColor=white)
![Riverpod](https://img.shields.io/badge/Riverpod-3-0F766E)
![Drift](https://img.shields.io/badge/Drift-SQLite-0E7490)
![Tests](https://img.shields.io/badge/tests-26-10B981)
![License](https://img.shields.io/badge/license-MIT-7c3aed)

</div>

<p align="center">
  <img src="docs/screenshots/showcase.png" alt="FieldLog screens: today's jobs, checklist while offline, outbox with retries, conflict review, dark mode" width="100%"/>
</p>

Most apps work fine in the office and fall apart in a basement, a lift or a rooftop with one bar of signal. FieldLog is built for exactly those places. A technician gets jobs, fills checklists, takes photos, captures a signature and GPS, and **all of it works with zero network**. Changes go into a local outbox and sync on their own when the connection comes back. If someone at the office edited the same job, the app merges what it safely can and asks only about real clashes.

## ✨ Features

| | Feature |
| :---: | --- |
| 📋 | Jobs for today and upcoming, with priority, progress ring and a sync badge on each job |
| ✅ | Checklists built from a template: yes/no, numbers, text and photos |
| 📷 | Photos compressed on the phone and uploaded in the background, with retry |
| ✍️ | Customer signature pad and GPS stamp when the job is completed |
| 📴 | Works fully offline. Every edit is saved locally first, nothing waits on the network |
| 🔁 | Outbox with exponential backoff and jitter, idempotent retries, and a "failed" state with manual retry |
| 🔀 | Field-level 3-way merge: different fields changed on both sides merge on their own |
| ⚖️ | Conflict screen: "on this phone" vs "on the server", one pick per field |
| 🧪 | Built-in network simulator (online / flaky / offline) and "play the other person" buttons to see all of the above live |
| 🌙 | Light and dark mode |

## 📱 Screens

| Today's jobs | Offline checklist | Outbox & retries | Conflict review | Dark, offline | Network simulator |
| :---: | :---: | :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/01_jobs.png" width="140"/> | <img src="docs/screenshots/02_checklist_offline.png" width="140"/> | <img src="docs/screenshots/03_sync_queue.png" width="140"/> | <img src="docs/screenshots/04_conflict.png" width="140"/> | <img src="docs/screenshots/05_jobs_dark_offline.png" width="140"/> | <img src="docs/screenshots/06_network_sheet.png" width="140"/> |

<details>
<summary>▶️ Quick tour (GIF)</summary>
<p align="center"><img src="docs/screenshots/demo.gif" width="300"/></p>
</details>

Screens are rendered from the real widgets with demo data (`flutter test screenshot --update-goldens`), so they always match the code.

## 🔄 How sync works

```
 tap / type ──► field_sync ──► SQLite ──► sync ──► server
                                          1. upload files
                                          2. push the changed fields
                                          3. pull changes since the cursor
```

- **Local first.** Every edit is written to SQLite right away. The UI only reads from the database, so it never waits on the network.
- **One outbox entry per job.** Only the changed fields are sent, and ten quick edits go out as one request.
- **Idempotency keys.** A retry reuses the same key. If the server saved a change but the response got lost, the retry gets the original answer back instead of applying it twice. Flaky mode in the simulator loses responses on purpose to prove this.
- **Backoff with jitter.** Failures wait `random(10%..100%) × min(cap, 2s × 2^n)`, so a hundred phones coming back online don't all retry in the same second. After 8 tries an item is parked as failed until you tap retry. Being offline doesn't count as a try, so those edits go out on their own when the network is back.
- **Optimistic concurrency.** Every push says which version it started from. If someone else got there first, the server answers 409 with its copy.
- **Field-level 3-way merge.** Using the base copy, each field is checked on its own: changed only here, only there, or on both sides. Only the last case needs a human.
- **Files first.** A job is never pushed while a photo it points to is still uploading.
- **Delta pull.** The client keeps a cursor and only gets records changed since then.

The sync engine started in this app and is now its own package: [`field_sync`](https://pub.dev/packages/field_sync), with [`field_sync_drift`](https://pub.dev/packages/field_sync_drift) for the SQLite storage ([source](https://github.com/mjdeveloper1995/field_sync)). This repo shows how to use it in a full app: the HTTP transport, the conflict screen and a small server.

## 🏗️ Architecture

```
lib/
├── core/          # theme, router (go_router), formatting
├── data/          # Job model, JobRepository, FileStore, Drift database for files and the activity log
├── sync/          # HTTP transport, SyncController, activity log, network modes
├── services/      # GPS (geolocator), camera (image_picker)
├── features/      # jobs, job_detail, outbox (sync screen), conflicts, network sheet
└── providers.dart # Riverpod wiring
packages/field_log_demo/  # demo jobs, shared by the app and the server
server/                   # tiny shelf server using field_sync
```

- **State:** Riverpod 3 (`Notifier`, `StreamProvider`, overrides for tests)
- **Storage:** Drift on SQLite, reactive queries straight into the UI
- **Networking:** Dio, with timeouts mapped to retryable vs permanent errors
- **Sync triggers:** a local edit (debounced), network coming back, app resume, the next scheduled retry, and a slow periodic pull

## 🚀 Getting started

```bash
git clone https://github.com/mjdeveloper1995/flutter-offline-field-app.git
cd flutter-offline-field-app
flutter pub get
flutter run
```

That's it. By default the app runs in **demo mode** with the sync server inside the app, so you can try everything with no setup. Tap the **Online** pill in the top bar to open the network simulator.

**Try this:** switch to Offline, answer a few checklist items on JOB-1042 and add a photo. See the banner count go up. Open the network sheet, tap "Teammate answers Output at noon", give your own different answer, then go back Online. You'll get the conflict screen.

### 🖥️ With the real server

```bash
cd server && dart pub get && dart run bin/server.dart --port 8080
# in another terminal (Android emulator reaches your machine at 10.0.2.2)
flutter run --dart-define=SYNC_URL=http://10.0.2.2:8080
```

The server stores its data in `server/data.json`. To play the office:

```bash
curl -X POST localhost:8080/admin/edit/JOB-1042 -d '{"notes":"Office: bring the ladder"}'
```

## ✅ Quality

26 automated tests, all run on every push by GitHub Actions:

- **Widgets (8):** jobs list, offline banner, checklist saves, conflict flow, a job deleted by the office, sync screen, photo capture, network sheet
- **Sync (10):** the job repository, network modes, and the HTTP transport against the real server over a socket
- **Server (8):** routes, 409 on stale versions, bad input, uploads

The engine has its own tests in the [`field_sync` repo](https://github.com/mjdeveloper1995/field_sync), including random edits from three users on a bad network.

```bash
flutter analyze && flutter test
cd server && dart test
```

## 👋 About the author

Built by **[Mayur Jain](https://github.com/mjdeveloper1995)**, Senior Mobile Application Developer with 10+ years in Android and Flutter.

**Need an app that keeps working when the network doesn't?**
[Website](https://mayur-bio.web.app) · [LinkedIn](https://www.linkedin.com/in/mayurjain-mobile) · [Email](mailto:mjdeveloper.ind@gmail.com)

## 📄 License

[MIT](LICENSE)
