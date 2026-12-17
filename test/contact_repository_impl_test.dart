import 'package:contacts_manager/data/contact_repository_impl.dart';
import 'package:contacts_manager/data/sync_queue.dart';
import 'package:contacts_manager/data/contact_errors.dart';
import 'package:contacts_manager/data/contact_data_sources.dart';
import 'package:contacts_manager/domain/data_sources.dart';
import 'package:contacts_manager/domain/usecases/create_contact.dart';
import 'package:contacts_manager/domain/usecases/delete_contact.dart';
import 'package:contacts_manager/domain/usecases/get_contact.dart';
import 'package:contacts_manager/domain/usecases/load_contacts_page.dart';
import 'package:contacts_manager/domain/usecases/refresh_contacts.dart';
import 'package:contacts_manager/domain/usecases/search_contacts.dart';
import 'package:contacts_manager/domain/usecases/sync_pending.dart';
import 'package:contacts_manager/domain/usecases/update_contact.dart';
import 'package:contacts_manager/models/contact.dart';
import 'package:contacts_manager/state/contacts_controller.dart';
import 'package:contacts_manager/state/default_contact_usecases.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockLocalDataSource extends Mock implements ContactLocalDataSource {}

class MockRemoteDataSource extends Mock implements ContactRemoteDataSource {}

class MockConnectivityService extends Mock implements ConnectivityService {}

class MockSyncQueue extends Mock implements SyncQueue {}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    registerFallbackValue(
      const Contact(id: 'fallback', firstName: 'Fallback', lastName: 'Contact'),
    );
  });

  late MockLocalDataSource local;
  late MockRemoteDataSource remote;
  late MockConnectivityService connectivity;
  late MockSyncQueue syncQueue;
  late ContactRepositoryImpl repository;
  final stored = <String, Contact>{};

  Future<
    ({
      SqliteContactLocalDataSource local,
      MockRemoteDataSource remote,
      MockConnectivityService connectivity,
      MockSyncQueue syncQueue,
      ContactRepositoryImpl repository,
    })
  >
  createSqliteRepository() async {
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
    final syncQueue = MockSyncQueue();
    when(() => connectivity.isOnline).thenAnswer((_) async => true);
    when(() => connectivity.changes).thenAnswer((_) => const Stream.empty());
    when(() => syncQueue.events).thenAnswer((_) => const Stream.empty());
    when(() => syncQueue.flush()).thenAnswer((_) async {});
    when(() => syncQueue.retryFailed()).thenAnswer((_) async {});
    return (
      local: local,
      remote: remote,
      connectivity: connectivity,
      syncQueue: syncQueue,
      repository: ContactRepositoryImpl(
        local: local,
        remote: remote,
        connectivity: connectivity,
        syncQueue: syncQueue,
      ),
    );
  }

  setUp(() {
    local = MockLocalDataSource();
    remote = MockRemoteDataSource();
    connectivity = MockConnectivityService();
    syncQueue = MockSyncQueue();
    stored.clear();
    when(() => connectivity.isOnline).thenAnswer((_) async => true);
    when(
      () => local.loadContacts(),
    ).thenAnswer((_) async => stored.values.toList());
    when(
      () => local.loadContactsPage(
        skip: any(named: 'skip'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((invocation) async {
      final skip = invocation.namedArguments[#skip] as int;
      final limit = invocation.namedArguments[#limit] as int;
      return stored.values.skip(skip).take(limit).toList();
    });
    when(() => local.upsertRemoteContact(any())).thenAnswer((invocation) async {
      final contact = invocation.positionalArguments.single as Contact;
      final existing = stored[contact.id];
      if (existing == null || existing.syncStatus == ContactSyncStatus.synced) {
        stored[contact.id] = contact;
      }
    });
    repository = ContactRepositoryImpl(
      local: local,
      remote: remote,
      connectivity: connectivity,
      syncQueue: syncQueue,
    );
  });

  test(
    'online search upserts remote results then returns the local query',
    () async {
      const remoteContact = Contact(
        id: 'api_8',
        firstName: 'Ada',
        lastName: 'Lovelace',
        email: 'ada@example.com',
      );
      when(() => remote.search('ada')).thenAnswer((_) async => [remoteContact]);

      final results = await repository.search(' ADA ');

      expect(results.single.firstName, 'Ada');
      expect(results.single.email, remoteContact.email);
      verify(() => remote.search('ada')).called(1);
      verify(() => local.upsertRemoteContact(remoteContact)).called(1);
      verify(() => local.loadContacts()).called(1);
    },
  );

  test('online page load stores each remote contact locally', () async {
    const remoteContact = Contact(
      id: 'api_12',
      firstName: 'Grace',
      lastName: 'Hopper',
      email: 'grace@example.com',
    );
    when(
      () => remote.fetchPage(skip: 0, limit: 20),
    ).thenAnswer((_) async => [remoteContact]);

    final results = await repository.fetchPage(skip: 0);

    expect(results.contacts, [remoteContact]);
    expect(stored['api_12']?.firstName, 'Grace');
    verify(() => local.upsertRemoteContact(remoteContact)).called(1);
    verifyNever(() => syncQueue.enqueue(any(), any()));
  });

  test(
    'offline page load returns a local page without remote access',
    () async {
      final contacts = List.generate(
        4,
        (index) => Contact(
          id: 'local_$index',
          firstName: 'Contact',
          lastName: '$index',
        ),
      );
      stored.addEntries(
        contacts.map((contact) => MapEntry(contact.id, contact)),
      );
      when(() => connectivity.isOnline).thenAnswer((_) async => false);

      final results = await repository.fetchPage(skip: 1, limit: 2);

      expect(results.contacts.map((contact) => contact.id), [
        'local_1',
        'local_2',
      ]);
      verify(() => local.loadContactsPage(skip: 1, limit: 2)).called(1);
      verifyNever(() => remote.fetchPage(skip: any(named: 'skip')));
    },
  );

  test('offline create, edit, and delete enqueue locally only', () async {
    when(() => connectivity.isOnline).thenAnswer((_) async => false);
    when(() => local.saveAndEnqueue(any(), any())).thenAnswer((_) async {});
    when(() => local.deleteAndEnqueue(any())).thenAnswer((_) async {});
    const contact = Contact(
      id: 'local_1',
      firstName: 'Ada',
      lastName: 'Lovelace',
    );

    await repository.saveAndEnqueue('create', contact);
    await repository.saveAndEnqueue(
      'update',
      contact.copyWith(firstName: 'Augusta'),
    );
    await repository.deleteAndEnqueue(contact);

    final created =
        verify(
              () => local.saveAndEnqueue('create', captureAny()),
            ).captured.single
            as Contact;
    final updated =
        verify(
              () => local.saveAndEnqueue('update', captureAny()),
            ).captured.single
            as Contact;
    final deleted =
        verify(() => local.deleteAndEnqueue(captureAny())).captured.single
            as Contact;
    expect(created.id, contact.id);
    expect(updated.firstName, 'Augusta');
    expect(deleted.id, contact.id);
    verifyNever(() => remote.create(any()));
    verifyNever(() => remote.update(any()));
    verifyNever(() => remote.delete(any()));
  });

  test('remote timeout remains typed and does not change local data', () async {
    const localContact = Contact(
      id: 'api_8',
      firstName: 'Saved',
      lastName: 'Contact',
    );
    stored[localContact.id] = localContact;
    when(
      () => remote.fetchPage(skip: 0, limit: 20),
    ).thenThrow(const TimeoutFailure('request timed out'));

    final result = await repository.fetchPage(skip: 0);

    expect(result.contacts, [localContact]);
    expect(result.failure, isA<TimeoutFailure>());
    expect(stored, {localContact.id: localContact});
    verifyNever(() => local.upsertRemoteContact(any()));
  });

  test(
    'remote server failure remains typed and does not change local data',
    () async {
      const localContact = Contact(
        id: 'api_8',
        firstName: 'Saved',
        lastName: 'Contact',
      );
      stored[localContact.id] = localContact;
      when(
        () => remote.fetchPage(skip: 0, limit: 20),
      ).thenThrow(const ServerFailure('server unavailable'));

      final result = await repository.fetchPage(skip: 0);

      expect(result.contacts, [localContact]);
      expect(result.failure, isA<ServerFailure>());
      expect(stored, {localContact.id: localContact});
      verifyNever(() => local.upsertRemoteContact(any()));
    },
  );

  test('SQLite page load preserves a pending local edit', () async {
    final setup = await createSqliteRepository();
    const localEdit = Contact(
      id: 'api_18',
      firstName: 'Local',
      lastName: 'Edit',
      email: 'local@example.com',
      syncStatus: ContactSyncStatus.pending,
    );
    await setup.local.saveAndEnqueue('update', localEdit);
    when(() => setup.remote.fetchPage(skip: 0, limit: 20)).thenAnswer(
      (_) async => const [
        Contact(
          id: 'api_18',
          firstName: 'Server',
          lastName: 'Version',
          email: 'server@example.com',
        ),
      ],
    );

    final page = await LoadContactsPage(setup.repository)(skip: 0);

    expect(page.contacts, [localEdit]);
    expect(await setup.local.loadContacts(), [localEdit]);
  });

  test(
    'refresh updates an existing synced contact from server fields',
    () async {
      final setup = await createSqliteRepository();
      const oldContact = Contact(
        id: 'api_18',
        firstName: 'Old',
        lastName: 'Name',
        email: 'old@example.com',
      );
      const serverContact = Contact(
        id: 'api_18',
        firstName: 'Updated',
        lastName: 'Name',
        email: 'new@example.com',
      );
      await setup.local.saveContact(oldContact);
      when(
        () => setup.remote.fetchPage(skip: 0, limit: 20),
      ).thenAnswer((_) async => [serverContact]);

      final result = await RefreshContacts(setup.repository)();

      expect(result.contacts, [serverContact]);
      expect(await setup.local.loadContacts(), [serverContact]);
    },
  );

  test(
    'controller state matches local SQLite query after online refresh',
    () async {
      final setup = await createSqliteRepository();
      const updated = Contact(
        id: 'api_18',
        firstName: 'Updated',
        lastName: 'Contact',
      );
      const inserted = Contact(
        id: 'api_19',
        firstName: 'New',
        lastName: 'Contact',
      );
      await setup.local.saveContact(
        updated.copyWith(
          firstName: 'Old',
          syncStatus: ContactSyncStatus.synced,
        ),
      );
      when(
        () => setup.remote.fetchPage(skip: 0, limit: 20),
      ).thenAnswer((_) async => [updated, inserted]);
      const secondPageContact = Contact(
        id: 'api_20',
        firstName: 'Page Two',
        lastName: 'Contact',
      );
      when(
        () => setup.remote.fetchPage(skip: 20, limit: 20),
      ).thenAnswer((_) async => [secondPageContact]);
      final repository = setup.repository;
      final controller = ContactsController(
        autoRefresh: false,
        useCases: ContactUseCases(
          loadContactsPage: LoadContactsPage(repository),
          refreshContacts: RefreshContacts(repository),
          searchContacts: SearchContacts(repository),
          getContact: GetContact(repository),
          createContact: CreateContact(repository),
          updateContact: UpdateContact(repository),
          deleteContact: DeleteContact(repository),
          syncPending: SyncPending(repository),
        ),
      );
      addTearDown(controller.dispose);
      while (controller.isInitializing) {
        await Future<void>.delayed(Duration.zero);
      }

      await controller.refresh();
      expect(controller.contacts, await setup.local.loadContacts());

      await controller.loadNextPage();
      expect(controller.contacts, await setup.local.loadContacts());
    },
  );

  test('offline page use case reads SQLite only', () async {
    final setup = await createSqliteRepository();
    const contact = Contact(
      id: 'local_1',
      firstName: 'Offline',
      lastName: 'Only',
    );
    await setup.local.saveContact(contact);
    when(() => setup.connectivity.isOnline).thenAnswer((_) async => false);

    final result = await LoadContactsPage(setup.repository)(skip: 0);

    expect(result.contacts, [contact]);
    expect(result.failure, isNull);
    verifyNever(() => setup.remote.fetchPage(skip: any(named: 'skip')));
  });

  test(
    'online search preserves a pending local contact over remote data',
    () async {
      const pendingContact = Contact(
        id: 'api_8',
        firstName: 'Ada Local',
        lastName: 'Lovelace',
        email: 'ada@example.com',
        syncStatus: ContactSyncStatus.pending,
      );
      stored[pendingContact.id] = pendingContact;
      when(() => remote.search('ada')).thenAnswer(
        (_) async => const [
          Contact(
            id: 'api_8',
            firstName: 'Remote Ada',
            lastName: 'Lovelace',
            email: 'ada@example.com',
          ),
        ],
      );

      final results = await repository.search('ada');

      expect(results.single, pendingContact);
      verify(() => local.upsertRemoteContact(any())).called(1);
    },
  );

  test(
    'offline search reads local data without calling the remote source',
    () async {
      const contact = Contact(
        id: 'api_8',
        firstName: 'Ada',
        lastName: 'Lovelace',
        email: 'ada@example.com',
      );
      stored[contact.id] = contact;
      when(() => connectivity.isOnline).thenAnswer((_) async => false);

      expect((await repository.search('ada')).single, contact);
      verifyNever(() => remote.search(any()));
      verify(() => local.loadContacts()).called(1);
    },
  );

  test('remote search failure falls back to local data', () async {
    const contact = Contact(
      id: 'api_8',
      firstName: 'Ada',
      lastName: 'Lovelace',
      email: 'ada@example.com',
    );
    stored[contact.id] = contact;
    when(() => remote.search('ada')).thenThrow(StateError('network down'));

    expect((await repository.search('ada')).single, contact);
    verify(() => remote.search('ada')).called(1);
    verify(() => local.loadContacts()).called(1);
    verifyNever(() => local.upsertRemoteContact(any()));
  });
}
