import 'package:contacts_manager/data/contact_errors.dart';
import 'package:contacts_manager/domain/contact_repository.dart';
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
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_contact_repository.dart';

final _firstPage = List.generate(
  20,
  (index) => Contact(
    id: 'api_$index',
    firstName: 'Page',
    lastName: 'One $index',
    email: 'page$index@example.com',
  ),
);
const _secondPage = [
  Contact(
    id: 'api_20',
    firstName: 'Page',
    lastName: 'Two 20',
    email: 'page20@example.com',
  ),
];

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
  test('controller keeps page one visible and retries page two once', () async {
    final repository = FakeContactRepository(online: true, autoSync: false);
    addTearDown(repository.dispose);
    var pageTwoFails = true;
    final requests = <int>[];
    repository.fetchPageHandler = ({required skip, limit = 20}) async {
      requests.add(skip);
      if (skip == 0) {
        repository.cacheRemoteContacts(_firstPage);
        return ContactPageResult(contacts: _firstPage);
      }
      if (pageTwoFails) {
        throw const NetworkFailure('page disconnected');
      }
      repository.cacheRemoteContacts(_secondPage);
      return const ContactPageResult(contacts: _secondPage);
    };
    final controller = ContactsController(
      autoRefresh: false,
      useCases: _useCases(repository),
    );
    addTearDown(controller.dispose);
    await _waitUntilInitialized(controller);

    await controller.refresh();
    expect(controller.contacts, _firstPage);
    await controller.loadNextPage();

    expect(controller.contacts, _firstPage);
    expect(controller.apiErrorMessage, isNotNull);
    expect(requests, [0, 20]);

    await controller.loadNextPage();
    expect(requests, [0, 20]);

    pageTwoFails = false;
    await controller.retryNextPage();

    expect(requests, [0, 20, 20]);
    expect(controller.contacts, [..._firstPage, ..._secondPage]);
    expect(
      controller.contacts.map((contact) => contact.id).toSet(),
      hasLength(21),
    );
    expect(controller.apiErrorMessage, isNull);
  });

  testWidgets(
    'pagination failure has a footer Retry and recovers without duplicates',
    (tester) async {
      final repository = FakeContactRepository(online: true, autoSync: false);
      addTearDown(repository.dispose);
      var pageTwoFails = true;
      final requests = <int>[];
      repository.fetchPageHandler = ({required skip, limit = 20}) async {
        requests.add(skip);
        if (skip == 0) {
          repository.cacheRemoteContacts(_firstPage);
          return ContactPageResult(contacts: _firstPage);
        }
        if (pageTwoFails) {
          throw const NetworkFailure('page disconnected');
        }
        repository.cacheRemoteContacts(_secondPage);
        return const ContactPageResult(contacts: _secondPage);
      };
      await tester.pumpWidget(
        ProviderScope(
          overrides: [contactRepositoryProvider.overrideWithValue(repository)],
          child: const ContactsManagerApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 2600));
      await tester.pumpAndSettle();

      expect(requests, [0]);
      expect(find.text('Page One 0'), findsOneWidget);

      await tester.drag(find.byType(ListView).last, const Offset(0, -4000));
      await tester.pumpAndSettle();
      expect(requests, [0, 20]);
      expect(find.text('Page One 0'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      expect(requests, [0, 20]);

      pageTwoFails = false;
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(requests, [0, 20, 20]);
      expect(find.text('Page One 0'), findsOneWidget);
      expect(find.text('Page Two 20'), findsOneWidget);
      expect(find.text('21 Contacts'), findsOneWidget);
      expect(repository.mutationCount, 0);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _waitUntilInitialized(ContactsController controller) async {
  while (controller.isInitializing) {
    await Future<void>.delayed(Duration.zero);
  }
}
