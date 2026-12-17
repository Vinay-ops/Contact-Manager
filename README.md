# Contacts Manager

[![Flutter checks](https://github.com/Vinay-ops/Contact-Manager/actions/workflows/flutter.yml/badge.svg?branch=main)](https://github.com/Vinay-ops/Contact-Manager/actions/workflows/flutter.yml)

Offline-first Flutter contacts manager using SQLite, Riverpod, GoRouter, and DummyJSON.

## Requirements and commands

Verified local toolchain output:

```text
Flutter 3.44.1 • channel stable • https://github.com/flutter/flutter.git
Framework • revision 924134a44c (7 months ago) • 2026-05-29 12:13:22 -0400
Engine • hash 39b1f7043775b9578bbb26a1676e79c4e31c8b5e (revision c416acfeb8) (6 months ago) • 2026-05-27 20:19:31.000Z
Tools • Dart 3.12.1 • DevTools 2.57.0
```

```powershell
cmd /c "flutter pub get"
cmd /c "flutter run"
cmd /c "flutter analyze"
cmd /c "flutter test --coverage"
cmd /c "flutter build apk --release"
```

## Submission artifact

No APK or screen recording is stored in this repository; do not commit generated artifacts.

CI builds and publishes the artifact: pushing a `v*` tag runs the test suite and then, on success, builds the release APK and attaches `app-release.zip` to a GitHub Release named after the tag (e.g. tag `v2.0` → release `v2.0`).

```powershell
git tag v2.0
git push origin v2.0
```

To build and package it locally instead:

```powershell
cmd /c "flutter build apk --release"
Compress-Archive -Path build\app\outputs\flutter-apk\app-release.apk -DestinationPath app-release.zip
```

`flutter build apk` produces a single universal `app-release.apk` at `build/app/outputs/flutter-apk/`, containing all CPU architectures, so it installs on any Android phone. A 60–90 second demo recording may be attached alongside the zip.

## Architecture

```mermaid
flowchart TD
  UI[screens and widgets] --> R[Riverpod providers]
  R --> C[ContactsController]
  C --> U[domain use-cases]
  U --> I[ContactRepository interface]
  I --> IM[ContactRepositoryImpl]
  IM --> L[SQLite local data source]
  IM --> Q[Persistent sync queue]
  IM --> N[DummyJSON remote data source]
  IM --> K[Connectivity service]
```

The UI observes presentation state and never accesses data sources. Use-cases depend only on the abstract repository, and Riverpod providers are overridable in tests.

`package:http` is used because it is explicitly allowed by the brief and has a smaller surface area for this app. Every request has an eight-second timeout; the data source converts timeout, HTTP status, and other transport failures into typed contact failures before they reach the repository or controller.

Riverpod provides explicit dependency injection without global service locators and makes repository/use-case replacement straightforward in tests. SQLite is the source of truth because it preserves contacts and queued mutations across launches and offline periods.

## Offline and synchronization

Create, edit, and delete mutations write local data and their queue changes in one SQLite transaction. Create/edit forms remain open and show a snackbar if persistence fails. A delete removes the row from the controller immediately; a persistence failure restores it and shows an error. Successful local saves appear from the local database with pending status before synchronization. Queue records contain the action, payload, retry count, and `nextRetryAt`. Flushes skip records whose retry time has not arrived and use capped exponential backoff. After five failed attempts, an item is marked `failed` and automatic flushes leave it untouched; the user's Retry action resets its retry count and queues it again. Successful records are marked `synced` and removed from the queue. Connectivity restoration triggers a flush, while a connection loss leaves the queue record pending.

Queue compaction handles the required ordering cases:

- create → edit remains one create with the latest payload;
- create → delete removes both operations and never calls the server;
- edit → delete keeps only the delete;
- a successful create response can replace a temporary local ID with the returned server ID.

The list displays a per-contact sync indicator. The sync screen shows recent mutation entries and pending/failed counts. DummyJSON mutations are simulated by the service, so local SQLite remains authoritative.

Search is debounced at 350ms. While online, it calls DummyJSON's `/users/search?q=...`, upserts remote matches into SQLite only when the matching local contact is absent or already `synced`, then returns a local SQLite query. Pending, syncing, and failed local changes are preserved. When offline or when the remote search fails, results come only from the local query; network results are never passed directly to the UI.

Pagination and refresh follow the same local-source-of-truth rule. An online page is fetched, upserted into SQLite, and then queried from SQLite for the requested offset and limit. Refresh fetches page one and updates existing synced rows from server data while leaving queued/local pending changes intact. Offline requests query the corresponding local page. Remote page failures also return the local page and expose an error with a Retry action; a failed next-page request does not replace existing list rows or advance the offset. The first launch can render an empty state when neither the service nor the local cache provides contacts.

## Tests and coverage

Run analysis and the complete test suite with:

```powershell
cmd /c "flutter analyze"
cmd /c "flutter test --coverage"
```

The suite covers contact serialization/equality, repository behavior, remote mapping/error handling, queue policy, form and detail layouts, pagination failure/retry behavior, the in-memory widget flow, and golden rendering. The current line coverage for `lib/domain` and `lib/data` is 84.8% (279/329 executable lines), calculated from `coverage/lcov.info`.

## Completed / Skipped / Known issues

### Completed

- Layered presentation/domain/data structure.
- Riverpod dependency injection with overridable repository and use-case providers.
- SQLite local storage and persistent sync queue with retry metadata.
- Typed network failures and bounded HTTP requests.
- Local-first create, edit, delete, pagination, search, and sync status indicators.
- Online search results are upserted before the local query is returned; offline and failed remote searches use local data only.
- Failed sync items stop auto-retrying after five attempts and resume only through the user's Retry action.
- In-memory widget-test repository so Flutter tests do not require a platform SQLite plugin.

### Skipped

- City sorting and cursor pagination are not implemented.
- No background/WorkManager sync runs while the application is terminated.

### Known issues and assumptions

- DummyJSON create/update/delete endpoints are simulated and do not persist server-side.
- DummyJSON may return 404 for PUT/DELETE of an ID returned by a simulated local create. For contacts marked `createdLocally`, those mutation 404s are treated as simulated success; 404s for contacts fetched from the API remain real failures and are retried.
- Remote search and page upserts preserve local contacts with queued or unsynced changes. Synced contacts are replaced with the server snapshot rather than merged field-by-field.
- The widget flow uses a fake repository; SQLite queue behavior is covered with `sqflite_common_ffi`.
- A device or emulator is required for validating platform-specific SQLite behavior.
- A sync success means the simulated remote endpoint accepted the mutation; the local database remains the source of truth.
