# Contacts Manager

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
flutter pub get
flutter run
flutter analyze
flutter test --coverage
```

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

Create and edit mutations save the contact and its queue record in one SQLite transaction. The form remains open and reports a storage error if that transaction fails. Successful local saves appear from the local database with pending status before synchronization. Queue records contain the action, payload, retry count, and `nextRetryAt`. Flushes skip records whose retry time has not arrived, use capped exponential backoff, and stop retrying after the maximum attempt count; the affected contact is marked `failed`. Successful records are marked `synced` and removed from the queue. Connectivity restoration triggers a flush, while a connection loss leaves the queue record pending.

Queue compaction handles the required ordering cases:

- create → edit remains one create with the latest payload;
- create → delete removes both operations and never calls the server;
- edit → delete keeps only the delete;
- a successful create response can replace a temporary local ID with the returned server ID.

The list displays a per-contact sync indicator. The sync screen shows recent mutation entries and pending/failed counts. DummyJSON mutations are simulated by the service, so local SQLite remains authoritative.

Search is local and debounced at 350ms. Pagination stores each loaded page locally and does not load the complete remote dataset at once. The first launch can render an offline empty state when both connectivity and the local cache are unavailable.

## Tests and coverage

Run the complete suite with:

```powershell
flutter test --coverage
```

The suite covers contact serialization, remote mapping/error handling, queue policy, the in-memory widget flow, and golden rendering. Generate a domain/data-only percentage from `coverage/lcov.info` with a small `SF`/`DA` line-count script or `genhtml`.

## Completed / Skipped / Known issues

### Completed

- Layered presentation/domain/data structure.
- Riverpod dependency injection with overridable repository and use-case providers.
- SQLite local storage and persistent sync queue with retry metadata.
- Typed network failures and bounded HTTP requests.
- Local-first create, edit, delete, pagination, search, and sync status indicators.
- In-memory widget-test repository so Flutter tests do not require a platform SQLite plugin.

### Skipped

- Cursor pagination, city sorting, and additional theme/golden work requested as bonus features.
- Background sync while the application is terminated.

### Known issues and assumptions

- DummyJSON create/update/delete endpoints are simulated and do not persist server-side.
- DummyJSON may return 404 for PUT/DELETE of an ID returned by a simulated local create. For contacts marked `createdLocally`, those mutation 404s are treated as simulated success; 404s for contacts fetched from the API remain real failures and are retried.
- The widget flow uses a fake repository; SQLite queue behavior is covered with `sqflite_common_ffi`.
- Coverage is 70.3% for `lib/domain` and `lib/data` lines (`116/165` from `coverage/lcov.info`).
- A device or emulator is required for validating platform-specific SQLite behavior.
- A sync success means the simulated remote endpoint accepted the mutation; the local database remains the source of truth.
