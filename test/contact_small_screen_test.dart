import 'package:contacts_manager/domain/usecases/create_contact.dart';
import 'package:contacts_manager/domain/usecases/delete_contact.dart';
import 'package:contacts_manager/domain/usecases/get_contact.dart';
import 'package:contacts_manager/domain/usecases/load_contacts_page.dart';
import 'package:contacts_manager/domain/usecases/refresh_contacts.dart';
import 'package:contacts_manager/domain/usecases/search_contacts.dart';
import 'package:contacts_manager/domain/usecases/sync_pending.dart';
import 'package:contacts_manager/domain/usecases/update_contact.dart';
import 'package:contacts_manager/models/contact.dart';
import 'package:contacts_manager/screens/contact_detail_screen.dart';
import 'package:contacts_manager/screens/contact_form_screen.dart';
import 'package:contacts_manager/state/contacts_controller.dart';
import 'package:contacts_manager/state/default_contact_usecases.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_contact_repository.dart';

const _layouts = [
  (name: '320x568', size: Size(320, 568), textScale: 1.0),
  (name: 'landscape 800x360', size: Size(800, 360), textScale: 1.0),
  (name: '320x568 at 2x text', size: Size(320, 568), textScale: 2.0),
];

void main() {
  for (final layout in _layouts) {
    for (final nameCase in [
      (type: '200-character', value: List.filled(200, 'A').join()),
      (type: 'emoji', value: '😀'),
    ]) {
      final contact = Contact(
        id: 'layout-contact',
        firstName: nameCase.value,
        lastName: nameCase.type == 'emoji' ? 'Contact' : '',
        email: 'layout@example.com',
        phone: '+1 555 0100',
        company: 'Example Company',
        address: '1 Main Street',
      );

      testWidgets(
        'contact form fits ${layout.name} with ${nameCase.type} name',
        (tester) async {
          _setViewport(tester, layout.size);
          await tester.pumpWidget(
            _withTextScale(
              layout.textScale,
              ContactFormScreen(existingContact: contact),
            ),
          );
          await tester.pumpAndSettle();
          if (layout.textScale > 1) {
            expect(find.byTooltip('Cancel'), findsOneWidget);
          }

          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'contact details fit ${layout.name} with ${nameCase.type} name',
        (tester) async {
          _setViewport(tester, layout.size);
          final repository = FakeContactRepository(
            online: false,
            autoSync: false,
          );
          addTearDown(repository.dispose);
          await repository.save(contact);
          final controller = ContactsController(
            autoRefresh: false,
            useCases: _useCases(repository),
          );
          addTearDown(controller.dispose);

          await tester.pumpWidget(
            _withTextScale(
              layout.textScale,
              ContactDetailScreen(
                controller: controller,
                contactId: contact.id,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _withTextScale(double textScale, Widget home) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: home,
);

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
