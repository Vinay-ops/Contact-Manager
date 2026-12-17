import 'package:contacts_manager/domain/usecases/create_contact.dart';
import 'package:contacts_manager/domain/usecases/delete_contact.dart';
import 'package:contacts_manager/domain/usecases/get_contact.dart';
import 'package:contacts_manager/domain/usecases/load_contacts_page.dart';
import 'package:contacts_manager/domain/usecases/refresh_contacts.dart';
import 'package:contacts_manager/domain/usecases/search_contacts.dart';
import 'package:contacts_manager/domain/usecases/sync_pending.dart';
import 'package:contacts_manager/domain/usecases/update_contact.dart';
import 'package:contacts_manager/models/contact.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_contact_repository.dart';

void main() {
  test('contact use-cases delegate to the abstract repository', () async {
    final repository = FakeContactRepository(online: true);
    const contact = Contact(
      id: '1',
      firstName: 'Ada',
      lastName: 'Lovelace',
      email: 'ada@example.com',
    );

    await CreateContact(repository)(contact);
    expect((await GetContact(repository)('1'))?.fullName, 'Ada Lovelace');
    expect((await SearchContacts(repository)('ada')).single.id, '1');
    await UpdateContact(repository)(contact.copyWith(firstName: 'Grace'));
    expect((await GetContact(repository)('1'))?.firstName, 'Grace');
    expect((await LoadContactsPage(repository)(skip: 0)).contacts, isEmpty);
    expect((await RefreshContacts(repository)()).contacts, isEmpty);
    await SyncPending(repository)();
    await DeleteContact(repository)('1');
    expect(await GetContact(repository)('1'), isNull);
  });
}
