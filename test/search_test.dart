import 'package:contacts_manager/domain/usecases/create_contact.dart';
import 'package:contacts_manager/domain/usecases/delete_contact.dart';
import 'package:contacts_manager/domain/usecases/get_contact.dart';
import 'package:contacts_manager/domain/usecases/load_contacts_page.dart';
import 'package:contacts_manager/domain/usecases/refresh_contacts.dart';
import 'package:contacts_manager/domain/usecases/search_contacts.dart';
import 'package:contacts_manager/domain/usecases/sync_pending.dart';
import 'package:contacts_manager/domain/usecases/update_contact.dart';
import 'package:contacts_manager/domain/contact_repository.dart';
import 'package:contacts_manager/domain/data_sources.dart';
import 'package:contacts_manager/models/contact.dart';
import 'package:contacts_manager/state/contacts_controller.dart';
import 'package:contacts_manager/state/default_contact_usecases.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'helpers/fake_contact_repository.dart';

class MockSearchRepository extends Mock implements ContactRepository {}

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
  test('search trims and matches name, email, and phone across local contacts', () async {
    final repository = FakeContactRepository(online: false);
    await repository.save(const Contact(id: '1', firstName: 'Alice', lastName: 'Smith'));
    await repository.save(const Contact(id: '2', firstName: 'Bob', lastName: 'Jones', email: 'ali@example.com'));
    await repository.save(const Contact(id: '3', firstName: 'Cara', lastName: 'Jones', phone: '555-ALI-100'));
    await repository.save(const Contact(id: '4', firstName: 'David', lastName: 'Jones'));
    await repository.save(const Contact(id: '5', firstName: 'Eve', lastName: 'Jones'));
    final search = SearchContacts(repository);

    expect((await search('ali')).map((contact) => contact.id), ['1', '2', '3']);
    expect((await search('ALI')).map((contact) => contact.id), ['1', '2', '3']);
    expect((await search(' ali ')).map((contact) => contact.id), ['1', '2', '3']);
    expect((await search('')).length, 5);
  });

  test('search is debounced and runs against the local repository offline', () {
    fakeAsync((async) {
      final repository = FakeContactRepository(online: false);
      repository.save(const Contact(id: '1', firstName: 'Alice', lastName: 'Offline'));
      final controller = ContactsController(
        autoRefresh: false,
        useCases: _useCases(repository),
      );
      async.flushMicrotasks();

      controller.setSearchQuery('a');
      controller.setSearchQuery('al');
      async.elapse(const Duration(milliseconds: 349));
      expect(controller.searchQuery, isEmpty);
      async.elapse(const Duration(milliseconds: 1));
      async.flushMicrotasks();

      expect(controller.searchQuery, 'al');
      expect(controller.filteredContacts.single.fullName, 'Alice Offline');
      controller.dispose();
    });
  });

  test('a stale slow response cannot replace the latest search', () {
    fakeAsync((async) {
      final repository = MockSearchRepository();
      when(() => repository.loadLocal()).thenAnswer((_) async => const []);
      when(() => repository.isOnline).thenAnswer((_) async => true);
      when(() => repository.search(any())).thenAnswer((invocation) async {
        final query = invocation.positionalArguments.single as String;
        if (query == 'a') {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        return [Contact(id: query, firstName: query, lastName: 'result')];
      });
      when(() => repository.connectivityChanges).thenAnswer((_) => const Stream<bool>.empty());
      when(() => repository.syncEvents).thenAnswer((_) => const Stream<SyncQueueEvent>.empty());
      when(() => repository.pendingOperations()).thenAnswer((_) async => const []);
      when(() => repository.syncPending()).thenAnswer((_) async {});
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
      final controller = ContactsController(autoRefresh: false, useCases: useCases);
      async.flushMicrotasks();
      controller.setSearchQuery('a');
      async.elapse(const Duration(milliseconds: 350));
      controller.setSearchQuery('al');
      async.elapse(const Duration(milliseconds: 350));
      async.flushMicrotasks();
      expect(controller.filteredContacts.single.id, 'al');
      controller.dispose();
    });
  });

  test('saved contacts refresh local search results without duplicating edits', () async {
    final repository = FakeContactRepository(online: false, autoSync: false);
    for (var index = 0; index < 25; index++) {
      await repository.save(Contact(
        id: 'api_$index',
        firstName: index < 2 ? 'Created' : 'Contact',
        lastName: '$index',
        email: index < 2
            ? '${index == 0 ? 'a' : 'z'}-created@example.com'
            : 'contact$index@example.com',
      ));
    }
    final controller = ContactsController(
      autoRefresh: false,
      useCases: _useCases(repository),
    );
    await Future<void>.delayed(Duration.zero);
    controller.setSortOption(ContactSortOption.email);
    controller.setSearchQuery('created');
    await Future<void>.delayed(const Duration(milliseconds: 400));

    await controller.addContact(const Contact(
      id: 'local_created',
      firstName: 'Created',
      lastName: 'Contact',
      email: 'm-created@example.com',
      phone: '9876543210',
    ));

    expect(controller.totalCount, 26);
    expect(controller.filteredContacts.map((contact) => contact.id),
        ['api_0', 'local_created', 'api_1']);
    expect(
      controller.filteredContacts
          .singleWhere((contact) => contact.id == 'local_created')
          .syncStatus,
      ContactSyncStatus.pending,
    );
    expect((await repository.loadLocal()).length, 26);

    controller.setSearchQuery('revised');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await controller.updateContact(const Contact(
      id: 'local_created',
      firstName: 'Revised',
      lastName: 'Contact',
      email: 'revised@example.com',
      phone: '9876543210',
      syncStatus: ContactSyncStatus.pending,
      createdLocally: true,
    ));

    expect(controller.totalCount, 26);
    expect(controller.filteredContacts.single.id, 'local_created');
    expect(controller.findById('local_created')?.fullName, 'Revised Contact');
    expect(repository.mutationCount, 2);

    controller.dispose();
    await repository.dispose();
  });
}
