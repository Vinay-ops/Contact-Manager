import 'dart:async';

import 'package:contacts_manager/main.dart';
import 'package:contacts_manager/models/contact.dart';
import 'package:contacts_manager/state/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_contact_repository.dart';

final _inputs = <_FormInput>[
  _FormInput('phone', '9876543210', true),
  _FormInput('phone', '+91 98765 43210', true),
  _FormInput('phone', '+1 (555) 123-4567', true),
  _FormInput('phone', '98765-43210', true),
  _FormInput('phone', 'abc', false, error: 'Enter a valid phone number'),
  _FormInput('phone', '', false, error: 'Enter a valid phone number'),
  _FormInput('phone', 'abc1234567', false, error: 'Enter a valid phone number'),
  _FormInput('phone', '123', false, error: 'Enter a valid phone number'),
  _FormInput(
    'phone',
    '1234567890123456',
    false,
    error: 'Enter a valid phone number',
  ),
  _FormInput('phone', '  +91 98765 43210  ', true),
  _FormInput('email', 'a@b.co', true),
  _FormInput('email', 'first.last+tag@mail.example.com', true),
  _FormInput('email', ' a@b.co ', true),
  _FormInput('email', 'a@', false, error: 'Enter a valid email'),
  _FormInput('email', 'abc', false, error: 'Enter a valid email'),
  _FormInput('email', '', false, error: 'Email is required'),
  _FormInput('name', '  Alice  ', true),
  _FormInput('name', 'A' * 200, true),
  _FormInput('name', '😀', true),
  _FormInput('emptyName', '', false, error: 'Enter a first or last name'),
];

void main() {
  for (final editing in [false, true]) {
    for (final online in [true, false]) {
      for (final input in _inputs) {
        testWidgets(
          '${editing ? 'edit' : 'create'} ${online ? 'online' : 'offline'}: ${input.field} "${input.value}"',
          (tester) => _runInputCase(
            tester,
            editing: editing,
            online: online,
            input: input,
          ),
        );
      }
    }
  }

  testWidgets('an unchanged edit returns without writing a mutation', (
    tester,
  ) async {
    final repository = FakeContactRepository(online: false, autoSync: false);
    addTearDown(repository.dispose);
    const existing = Contact(
      id: 'api_5',
      firstName: 'Old',
      lastName: 'Contact',
      email: 'old@example.com',
      phone: '+1 555 0100',
      company: 'Old Company',
      address: 'Old Address',
    );
    await repository.save(existing);
    await _pumpApp(tester, repository);
    await tester.tap(find.text('Old Contact'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields[0].controller?.text, 'Old');
    expect(fields[1].controller?.text, 'Contact');
    expect(fields[2].controller?.text, 'old@example.com');
    expect(fields[3].controller?.text, '+1 555 0100');

    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(repository.mutationCount, 0);
    expect((await repository.loadLocal()).single.id, existing.id);
  });

  testWidgets(
    'a failed save stays on the form, shows an error, and can retry',
    (tester) async {
      final saveGate = Completer<void>();
      final repository = FakeContactRepository(online: false, autoSync: false)
        ..saveError = StateError('write failure')
        ..beforeSave = () => saveGate.future;
      addTearDown(repository.dispose);
      await _pumpApp(tester, repository);
      await tester.tap(find.text('Add Contact'));
      await tester.pumpAndSettle();
      await _enterValidForm(tester);

      await tester.tap(find.text('Save Contact'));
      await tester.tap(find.text('Save Contact'));
      await tester.pump();

      expect(repository.mutationCount, 1);
      saveGate.complete();
      await tester.pumpAndSettle();

      expect(repository.mutationCount, 1);
      expect(find.text('New Contact'), findsOneWidget);
      expect(find.textContaining('write failure'), findsOneWidget);

      repository.saveError = null;
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(repository.mutationCount, 2);
      expect(find.text('Alice Walker'), findsWidgets);
    },
  );
}

Future<void> _runInputCase(
  WidgetTester tester, {
  required bool editing,
  required bool online,
  required _FormInput input,
}) async {
  final repository = FakeContactRepository(online: online, autoSync: false);
  addTearDown(repository.dispose);
  const existing = Contact(
    id: 'api_5',
    firstName: 'Old',
    lastName: 'Contact',
    email: 'old@example.com',
    phone: '+1 555 0100',
    company: 'Old Company',
    address: 'Old Address',
  );
  if (editing) await repository.save(existing);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [contactRepositoryProvider.overrideWithValue(repository)],
      child: const ContactsManagerApp(),
    ),
  );
  await tester.pump(const Duration(milliseconds: 2600));
  await tester.pumpAndSettle();

  if (editing) {
    await tester.tap(find.text('Old Contact'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
  } else {
    await tester.tap(find.text('Add Contact'));
  }
  await tester.pumpAndSettle();

  final fields = find.byType(TextField);
  await tester.enterText(fields.at(0), 'Alice');
  await tester.enterText(fields.at(1), 'Walker');
  await tester.enterText(fields.at(2), 'alice@example.com');
  await tester.enterText(fields.at(3), '+1 555 0100');

  switch (input.field) {
    case 'phone':
      await tester.enterText(fields.at(3), input.value);
    case 'email':
      await tester.enterText(fields.at(2), input.value);
    case 'name':
      await tester.enterText(fields.at(0), input.value);
      await tester.enterText(fields.at(1), '');
    case 'emptyName':
      await tester.enterText(fields.at(0), '');
      await tester.enterText(fields.at(1), '');
  }

  await tester.tap(find.text(editing ? 'Save Changes' : 'Save Contact'));
  await tester.pumpAndSettle();

  if (input.isValid) {
    final expectedName = input.field == 'name'
        ? input.value.trim()
        : 'Alice Walker';
    expect(
      find.text(expectedName),
      findsWidgets,
      reason:
          '${input.field} "${input.value}" should save ${editing ? 'while editing' : 'when creating'}, ${online ? 'online' : 'offline'}',
    );
    final savedContacts = await repository.loadLocal();
    expect(savedContacts, hasLength(1));
    expect(savedContacts.single.syncStatus, ContactSyncStatus.pending);
    expect(repository.mutationCount, 1);
    if (input.field == 'name') {
      expect(savedContacts.single.firstName, input.value.trim());
    } else if (input.field == 'phone') {
      expect(savedContacts.single.phone, input.value.trim());
    } else if (input.field == 'email') {
      expect(savedContacts.single.email, input.value.trim());
    }
    if (editing) {
      expect(savedContacts.single.id, 'api_5');
      expect(savedContacts.single.company, 'Old Company');
      expect(savedContacts.single.address, 'Old Address');
    } else {
      expect(savedContacts.single.id, startsWith('local_'));
    }
  } else {
    expect(
      find.text(input.error!),
      findsOneWidget,
      reason: '${input.field} "${input.value}" should show an inline error',
    );
    if (input.field == 'phone') {
      await tester.enterText(fields.at(3), '9876543210');
    } else if (input.field == 'email') {
      await tester.enterText(fields.at(2), 'a@b.co');
    } else if (input.field == 'emptyName') {
      await tester.enterText(fields.at(1), 'Walker');
      await tester.pump();
      expect(find.text(input.error!), findsNothing);
    } else {
      await tester.enterText(fields.at(0), 'Alice');
    }
    await tester.tap(find.text(editing ? 'Save Changes' : 'Save Contact'));
    await tester.pumpAndSettle();
    expect(repository.mutationCount, 1);
    expect(
      (await repository.loadLocal()).single.syncStatus,
      ContactSyncStatus.pending,
    );
  }
}

Future<void> _pumpApp(
  WidgetTester tester,
  FakeContactRepository repository,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [contactRepositoryProvider.overrideWithValue(repository)],
      child: const ContactsManagerApp(),
    ),
  );
  await tester.pump(const Duration(milliseconds: 2600));
  await tester.pumpAndSettle();
}

Future<void> _enterValidForm(WidgetTester tester) async {
  final fields = find.byType(TextField);
  await tester.enterText(fields.at(0), 'Alice');
  await tester.enterText(fields.at(1), 'Walker');
  await tester.enterText(fields.at(2), 'alice@example.com');
  await tester.enterText(fields.at(3), '+1 555 0100');
}

class _FormInput {
  const _FormInput(this.field, this.value, this.isValid, {this.error});

  final String field;
  final String value;
  final bool isValid;
  final String? error;
}
