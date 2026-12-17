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
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_contact_repository.dart';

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
}
