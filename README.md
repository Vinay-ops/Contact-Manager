# Contacts Manager

Offline-first Flutter contacts manager using the existing screens unchanged.

## Run and test

```bash
flutter pub get
flutter run
flutter test --coverage
flutter analyze
```

The project targets Flutter stable 3.44.1 with Dart 3.12.1.

## Architecture

`screens/widgets -> Riverpod -> ContactsController -> repository -> SQLite/HTTP`

Screens observe `ContactsController` through Riverpod; widgets never perform database or network work. The repository contract, concrete SQLite/HTTP implementation, typed data exceptions, and composition root live under `lib/domain`, `lib/data`, and `lib/di`. SQLite is the local source of truth. DummyJSON is fetched in pages of 20 and records are upserted into the local store.

## Offline and sync behavior

Contacts are written locally first. Offline create, edit, and delete operations are appended to a FIFO SQLite queue and shown with pending status in the sync log. Connectivity changes trigger a queue flush; requests have an eight-second timeout, and a failed flush stops at the failed item so ordering is preserved for the next retry.

The ordering conflict case is edit-then-delete while offline: both queue entries retain insertion order, so the edit is sent before the delete. The final server intent is deletion, while the UI removes the row immediately. DummyJSON mutations are simulated, so the local database remains authoritative after a successful response.

Search is local and debounced by 350ms, so it works without connectivity and avoids stale keystroke requests. Pull-to-refresh and near-end pagination are connected to the existing list behavior; pagination never loads the complete remote dataset at once.

## Assumptions and known limitations

DummyJSON mutation endpoints do not persist changes by design; synchronization success means the simulated endpoint accepted the operation. The existing visual styling was intentionally preserved. Name, email, and phone validation are enforced by the supplied form behavior. CI runs analysis and tests on every push and pull request. Current tests cover the main create/detail flow, repository mapping/failure behavior, widget behavior, serialization, queue ordering/backoff, and golden rendering. The latest local run reports 866/1181 covered lines (73.33%). Coverage is generated at `coverage/lcov.info`; debug and release APKs are generated under `build/app/outputs/flutter-apk/`.
