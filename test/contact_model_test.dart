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
}
