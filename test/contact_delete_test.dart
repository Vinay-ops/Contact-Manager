import 'dart:async';

import 'package:contacts_manager/data/contact_data_sources.dart';
import 'package:contacts_manager/data/contact_repository_impl.dart';
import 'package:contacts_manager/data/sync_queue.dart';
import 'package:contacts_manager/domain/data_sources.dart';
import 'package:contacts_manager/domain/usecases/create_contact.dart';
import 'package:contacts_manager/domain/usecases/delete_contact.dart';
import 'package:contacts_manager/domain/usecases/get_contact.dart';
import 'package:contacts_manager/domain/usecases/load_contacts_page.dart';
import 'package:contacts_manager/domain/usecases/refresh_contacts.dart';
import 'package:contacts_manager/domain/usecases/search_contacts.dart';
import 'package:contacts_manager/domain/usecases/sync_pending.dart';
import 'package:contacts_manager/domain/usecases/update_contact.dart';
import 'package:contacts_manager/main.dart';
import 'package:contacts_manager/models/contact.dart';
import 'package:contacts_manager/state/contacts_controller.dart';
import 'package:contacts_manager/state/default_contact_usecases.dart';
import 'package:contacts_manager/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/fake_contact_repository.dart';

class MockRemoteDataSource extends Mock implements ContactRemoteDataSource {}

class MockConnectivityService extends Mock implements ConnectivityService {}

ContactUseCases _useCases(FakeContactRepository repository) => ContactUseCases(
  loadContactsPage: LoadContactsPage(repository),
  refreshContacts: RefreshContacts(repository),
  searchContacts: SearchContacts(repository),
  getContact: GetContact(repository),
  createContact: CreateContact(repository),
  updateContact: UpdateContact(repository),
  deleteContact: DeleteContact(repository),
  syncPending: SyncPending(repository),
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    registerFallbackValue(
      const Contact(id: 'fallback', firstName: 'Fallback', lastName: 'Contact'),
    );
  });

  const contact = Contact(
    id: 'api_8',
    firstName: 'Ada',
    lastName: 'Lovelace',
    phone: '9876543210',
  );

  test(
    'contact disappears before the delete persistence future completes',
    () async {
      final repository = FakeContactRepository(online: false, autoSync: false);
      await repository.save(contact);
      final controller = ContactsController(
        autoRefresh: false,
        useCases: _useCases(repository),
      );
      addTearDown(controller.dispose);
      addTearDown(repository.dispose);
      await _waitUntilInitialized(controller);

      final persistenceStarted = Completer<void>();
      final allowPersistence = Completer<void>();
      repository.beforeDelete = () {
        persistenceStarted.complete();
        return allowPersistence.future;
      };
      var wasNotifiedWithoutContact = false;
      controller.addListener(() {
        if (controller.findById(contact.id) == null) {
          wasNotifiedWithoutContact = true;
        }
      });

      var completed = false;
      final deletion = controller.deleteContact(contact.id).then((_) {
        completed = true;
      });
      await persistenceStarted.future;

      expect(controller.findById(contact.id), isNull);
      expect(wasNotifiedWithoutContact, isTrue);
      expect(completed, isFalse);

      allowPersistence.complete();
      await deletion;
      expect(completed, isTrue);
    },
  );

  test(
    'failed delete restores the row and propagates the persistence error',
    () async {
      final repository = FakeContactRepository(online: false, autoSync: false)
        ..deleteError = StateError('delete storage failed');
      await repository.save(contact);
      final controller = ContactsController(
        autoRefresh: false,
        useCases: _useCases(repository),
      );
      addTearDown(controller.dispose);
      addTearDown(repository.dispose);
      await _waitUntilInitialized(controller);

      await expectLater(
        controller.deleteContact(contact.id),
        throwsA(isA<StateError>()),
      );

      final restoredContact = controller.findById(contact.id);
      expect(restoredContact, isNotNull);
      expect(restoredContact!.id, contact.id);
      expect(restoredContact.fullName, contact.fullName);
      expect(restoredContact.syncStatus, ContactSyncStatus.pending);
    },
  );

  testWidgets('delete persistence failure is shown to the user', (
    tester,
  ) async {
    final repository = FakeContactRepository(online: false, autoSync: false)
      ..deleteError = StateError('delete storage failed');
    addTearDown(repository.dispose);
    await repository.save(contact);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [contactRepositoryProvider.overrideWithValue(repository)],
        child: const ContactsManagerApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pumpAndSettle();

    await tester.tap(find.text(contact.fullName));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Delete Contact'), 200);
    await tester.tap(find.text('Delete Contact'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    expect(
      find.text('Could not delete contact: Bad state: delete storage failed'),
      findsOneWidget,
    );
    expect(find.text(contact.fullName), findsOneWidget);
    expect((await repository.loadLocal()).single.id, contact.id);
  });

  test(
    'deleting a never-synced local contact removes its create queue item',
    () async {
      final database = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE contacts (id TEXT PRIMARY KEY, payload TEXT NOT NULL)',
            );
            await db.execute(
              'CREATE TABLE queue (id INTEGER PRIMARY KEY AUTOINCREMENT, contactId TEXT, action TEXT, payload TEXT, attempts INTEGER DEFAULT 0, nextRetryAt INTEGER)',
            );
          },
        ),
      );
      addTearDown(database.close);
      final local = SqliteContactLocalDataSource(database: database);
      final remote = MockRemoteDataSource();
      final connectivity = MockConnectivityService();
      when(() => connectivity.isOnline).thenAnswer((_) async => true);
      when(
        () => connectivity.changes,
      ).thenAnswer((_) => const Stream<bool>.empty());
      when(() => remote.create(any())).thenAnswer((_) async => null);
      when(() => remote.delete(any())).thenAnswer((_) async {});
      when(() => remote.update(any())).thenAnswer((_) async {});
      final queue = PersistentSyncQueue(local, remote, connectivity);
      final repository = ContactRepositoryImpl(
        local: local,
        remote: remote,
        connectivity: connectivity,
        syncQueue: queue,
      );
      final neverSynced = contact.copyWith(
        id: 'local_never_synced',
        createdLocally: true,
        syncStatus: ContactSyncStatus.pending,
      );
      await local.saveAndEnqueue('create', neverSynced);

      await DeleteContact(repository)(neverSynced.id);
      await queue.flush();

      expect(await local.loadContacts(), isEmpty);
      expect(await local.pendingOperations(), isEmpty);
      verifyNever(() => remote.create(any()));
      verifyNever(() => remote.delete(any()));
    },
  );

  test('sync log flips a queued change to synced once it completes', () async {
    final database = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE contacts (id TEXT PRIMARY KEY, payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE queue (id INTEGER PRIMARY KEY AUTOINCREMENT, contactId TEXT, action TEXT, payload TEXT, attempts INTEGER DEFAULT 0, nextRetryAt INTEGER)',
          );
        },
      ),
    );
    addTearDown(database.close);
    final local = SqliteContactLocalDataSource(database: database);
    final remote = MockRemoteDataSource();
    final connectivity = MockConnectivityService();
    when(() => connectivity.isOnline).thenAnswer((_) async => true);
    when(
      () => connectivity.changes,
    ).thenAnswer((_) => const Stream<bool>.empty());
    when(() => remote.create(any())).thenAnswer((_) async => null);
    when(() => remote.update(any())).thenAnswer((_) async {});
    when(() => remote.delete(any())).thenAnswer((_) async {});
    final queue = PersistentSyncQueue(local, remote, connectivity);
    final repository = ContactRepositoryImpl(
      local: local,
      remote: remote,
      connectivity: connectivity,
      syncQueue: queue,
    );
    final useCases = ContactUseCases(
      loadContactsPage: LoadContactsPage(repository),
      refreshContacts: RefreshContacts(repository),
      searchContacts: SearchContacts(repository),
      getContact: GetContact(repository),
      createContact: CreateContact(repository),
      updateContact: UpdateContact(repository),
      deleteContact: DeleteContact(repository),
      syncPending: SyncPending(repository),
    );
    final controller = ContactsController(
      autoRefresh: false,
      useCases: useCases,
    );
    addTearDown(controller.dispose);
    await _waitUntilInitialized(controller);

    await controller.addContact(
      const Contact(
        id: 'local_sync',
        firstName: 'Sync',
        lastName: 'Me',
        email: 'sync@example.com',
      ),
    );

    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (DateTime.now().isBefore(deadline) &&
        (controller.syncLogs.isEmpty ||
            controller.syncLogs.first.status != ContactSyncStatus.synced)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    expect(controller.syncLogs, isNotEmpty);
    expect(controller.syncLogs.first.contactId, 'local_sync');
    expect(controller.syncLogs.first.status, ContactSyncStatus.synced);
    expect(controller.pendingCount, 0);
    expect(await local.pendingOperations(), isEmpty);
  });
}

Future<void> _waitUntilInitialized(ContactsController controller) async {
  while (controller.isInitializing) {
    await Future<void>.delayed(Duration.zero);
  }
}
