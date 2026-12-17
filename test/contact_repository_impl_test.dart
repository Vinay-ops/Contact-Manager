import 'package:contacts_manager/data/contact_repository_impl.dart';
import 'package:contacts_manager/data/sync_queue.dart';
import 'package:contacts_manager/data/contact_errors.dart';
import 'package:contacts_manager/domain/data_sources.dart';
import 'package:contacts_manager/models/contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockLocalDataSource extends Mock implements ContactLocalDataSource {}

class MockRemoteDataSource extends Mock implements ContactRemoteDataSource {}

class MockConnectivityService extends Mock implements ConnectivityService {}

class MockSyncQueue extends Mock implements SyncQueue {}

void main() {
  setUpAll(() {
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
    when(() => local.saveContact(any())).thenAnswer((invocation) async {
      final contact = invocation.positionalArguments.single as Contact;
      stored[contact.id] = contact.copyWith(
        firstName: 'Local ${contact.firstName}',
      );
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

      expect(results.single.firstName, 'Local Ada');
      expect(results.single.email, remoteContact.email);
      verify(() => remote.search('ada')).called(1);
      verify(() => local.saveContact(remoteContact)).called(1);
      verify(() => local.loadContacts()).called(2);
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

    expect(results, [remoteContact]);
    expect(stored['api_12']?.firstName, 'Local Grace');
    verify(() => local.saveContact(remoteContact)).called(1);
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

      expect(results.map((contact) => contact.id), ['local_1', 'local_2']);
      verify(() => local.loadContacts()).called(1);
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

    await expectLater(
      repository.fetchPage(skip: 0),
      throwsA(isA<TimeoutFailure>()),
    );

    expect(stored, {localContact.id: localContact});
    verifyNever(() => local.saveContact(any()));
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

      await expectLater(
        repository.fetchPage(skip: 0),
        throwsA(isA<ServerFailure>()),
      );

      expect(stored, {localContact.id: localContact});
      verifyNever(() => local.saveContact(any()));
    },
  );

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
      verifyNever(() => local.saveContact(any()));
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
    verifyNever(() => local.saveContact(any()));
  });
}
