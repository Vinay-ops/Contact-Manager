import 'package:flutter_test/flutter_test.dart';
import 'package:contacts_manager/models/contact.dart';

void main() {
  test('contact JSON round trip preserves fields and sync status', () {
    const original = Contact(
      id: '1',
      firstName: 'Ada',
      lastName: 'Lovelace',
      email: 'ada@example.com',
      phone: '+1 555 0100',
      syncStatus: ContactSyncStatus.pending,
    );
    final copy = Contact.fromJson(original.toJson().cast<String, dynamic>());
    expect(copy.id, original.id);
    expect(copy.fullName, 'Ada Lovelace');
    expect(copy.syncStatus, ContactSyncStatus.pending);
  });

  test('contacts compare and hash by every value field', () {
    const contact = Contact(
      id: '1',
      firstName: 'Ada',
      lastName: 'Lovelace',
      email: 'ada@example.com',
      phone: '+1 555 0100',
      company: 'Analytical Engines',
      jobTitle: 'Programmer',
      address: 'London',
      photoUrl: 'https://example.com/ada.png',
      syncStatus: ContactSyncStatus.pending,
      createdLocally: true,
    );
    const equivalent = Contact(
      id: '1',
      firstName: 'Ada',
      lastName: 'Lovelace',
      email: 'ada@example.com',
      phone: '+1 555 0100',
      company: 'Analytical Engines',
      jobTitle: 'Programmer',
      address: 'London',
      photoUrl: 'https://example.com/ada.png',
      syncStatus: ContactSyncStatus.pending,
      createdLocally: true,
    );

    expect(contact, equivalent);
    expect(contact.hashCode, equivalent.hashCode);
    expect({contact, equivalent}, hasLength(1));
    expect(contact, isNot(contact.copyWith(id: '2')));
    expect(contact, isNot(contact.copyWith(firstName: 'Augusta')));
    expect(contact, isNot(contact.copyWith(lastName: 'King')));
    expect(contact, isNot(contact.copyWith(email: 'new@example.com')));
    expect(contact, isNot(contact.copyWith(phone: '5550100')));
    expect(contact, isNot(contact.copyWith(company: 'Other')));
    expect(contact, isNot(contact.copyWith(jobTitle: 'Other')));
    expect(contact, isNot(contact.copyWith(address: 'Other')));
    expect(contact, isNot(contact.copyWith(photoUrl: 'other.png')));
    expect(
      contact,
      isNot(contact.copyWith(syncStatus: ContactSyncStatus.failed)),
    );
    expect(contact, isNot(contact.copyWith(createdLocally: false)));
  });
}
