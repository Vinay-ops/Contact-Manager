import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:contacts_manager/main.dart';
import 'package:contacts_manager/state/providers.dart';
import 'package:contacts_manager/models/contact.dart';
import 'package:contacts_manager/widgets/contact_list_tile.dart';

import 'helpers/fake_contact_repository.dart';

void main() {
  testWidgets(
    'Starts with empty state (no mock data) and supports create/detail/edit/sync',
    (WidgetTester tester) async {
      final repository = FakeContactRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [contactRepositoryProvider.overrideWithValue(repository)],
          child: const ContactsManagerApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 2600));
      await tester.pumpAndSettle();

      // Initial state has 0 contacts and shows the EmptyStateCard.
      expect(find.text('0 Contacts'), findsOneWidget);
      expect(find.text('No Contacts Yet'), findsOneWidget);
      expect(find.text('Add Contact'), findsOneWidget);

      // Open New Contact form.
      await tester.tap(find.text('Add Contact'));
      await tester.pumpAndSettle();

      expect(find.text('New Contact'), findsOneWidget);

      // Enter name and invalid email to test validation card.
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Alice');
      await tester.enterText(fields.at(1), 'Walker');
      await tester.enterText(fields.at(3), '+1 555-0100');
      await tester.tap(find.text('Save Contact'));
      await tester.pumpAndSettle();

      expect(find.text('Email is required'), findsOneWidget);

      await tester.enterText(fields.at(2), 'invalid@');
      await tester.tap(find.text('Save Contact'));
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid email'), findsOneWidget);

      // Fix email and save.
      await tester.enterText(fields.at(2), 'alice@example.com');
      await tester.pump();
      await tester.tap(find.text('Save Contact'), warnIfMissed: false);
      await tester.tap(find.text('Save Contact'), warnIfMissed: false);
      await tester.pumpAndSettle();

      // Contact appears in grouped list.
      expect(find.text('1 Contact'), findsOneWidget);
      expect(find.text('Alice Walker'), findsOneWidget);

      // Open detail screen.
      await tester.tap(find.text('Alice Walker'));
      await tester.pumpAndSettle();

      expect(find.text('Call'), findsOneWidget);
      expect(find.text('Message'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Delete Contact'), 200);
      expect(find.text('Delete Contact'), findsOneWidget);

      // Return to Contacts and switch to Sync tab.
      await tester.tap(find.text('Contacts'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sync'));
      await tester.pumpAndSettle();

      expect(find.text('Sync Status'), findsOneWidget);
      expect(find.text('Recent & Pending Changes'), findsOneWidget);
      expect(find.text('Alice Walker'), findsOneWidget);
    },
  );

  testWidgets('long names remain usable at 2x text scale', (tester) async {
    const contact = Contact(
      id: 'long',
      firstName: 'مرحبا 😀 A very long contact name that should ellipsize',
      lastName: 'מספר נוסף',
      email: 'long@example.com',
      phone: '+1 555 0100',
    );
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(2.0)),
        child: MaterialApp(
          home: Scaffold(body: ContactListTile(contact: contact)),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('contacts with missing emails show a fallback in the list', (
    tester,
  ) async {
    const contact = Contact(
      id: 'legacy',
      firstName: 'Legacy',
      lastName: 'Contact',
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ContactListTile(contact: contact)),
      ),
    );

    expect(find.text('No email address'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
