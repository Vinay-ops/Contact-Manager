import 'dart:convert';

import 'package:contacts_manager/data/contact_data_sources.dart';
import 'package:contacts_manager/models/contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<SqliteContactLocalDataSource> createSource() async {
    final database = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE contacts (id TEXT PRIMARY KEY, payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE queue (id INTEGER PRIMARY KEY AUTOINCREMENT, contactId TEXT, action TEXT, payload TEXT, attempts INTEGER DEFAULT 0, nextRetryAt INTEGER)',
          );
        },
      ),
    );
    final source = SqliteContactLocalDataSource(database: database);
    addTearDown(() => database.close());
    return source;
  }

  const contact = Contact(
    id: 'local-1',
    firstName: 'Ada',
    lastName: 'Lovelace',
  );

  test('stores contacts and queue metadata in SQLite', () async {
    final source = await createSource();
    await source.saveContact(contact);
    expect((await source.loadContacts()).single.fullName, 'Ada Lovelace');
    await source.enqueue('update', contact);
    final row = (await source.pendingOperations()).single;
    expect(row['action'], 'update');
    await source.failOperation(row['id']!, 2, DateTime(2026, 1, 1));
    final failed = (await source.pendingOperations()).single;
    expect(failed['attempts'], 2);
    expect(failed['nextRetryAt'], DateTime(2026, 1, 1).millisecondsSinceEpoch);
  });

  test('saves a contact and its queue entry in one transaction', () async {
    final source = await createSource();
    final pending = contact.copyWith(syncStatus: ContactSyncStatus.pending);
    await source.saveAndEnqueue('create', pending);

    expect(
      (await source.loadContacts()).single.syncStatus,
      ContactSyncStatus.pending,
    );
    final operations = await source.pendingOperations();
    expect(operations, hasLength(1));
    expect(operations.single['action'], 'create');
    expect(operations.single['contactId'], pending.id);
  });

  test('rolls back the contact write when queue insertion fails', () async {
    final source = await createSource();
    await (await source.database).execute(
      "CREATE TRIGGER reject_queue BEFORE INSERT ON queue "
      "BEGIN SELECT RAISE(ABORT, 'queue unavailable'); END",
    );

    await expectLater(
      source.saveAndEnqueue('create', contact),
      throwsA(anything),
    );

    expect(await source.loadContacts(), isEmpty);
    expect(await source.pendingOperations(), isEmpty);
  });

  test('deletes the contact and queues delete in one transaction', () async {
    final source = await createSource();
    await source.saveContact(contact);
    await source.deleteAndEnqueue(contact);

    expect(await source.loadContacts(), isEmpty);
    final operations = await source.pendingOperations();
    expect(operations, hasLength(1));
    expect(operations.single['action'], 'delete');
    expect(operations.single['contactId'], contact.id);
  });

  test('rolls back contact deletion when queue insertion fails', () async {
    final source = await createSource();
    await source.saveContact(contact);
    await (await source.database).execute(
      "CREATE TRIGGER reject_queue BEFORE INSERT ON queue "
      "BEGIN SELECT RAISE(ABORT, 'queue unavailable'); END",
    );

    await expectLater(source.deleteAndEnqueue(contact), throwsA(anything));

    expect((await source.loadContacts()).single.id, contact.id);
    expect(await source.pendingOperations(), isEmpty);
  });

  test('manual retry resets failed queue state and contact status', () async {
    final source = await createSource();
    final failed = contact.copyWith(syncStatus: ContactSyncStatus.failed);
    await source.saveAndEnqueue('update', failed);
    final operation = (await source.pendingOperations()).single;
    await source.failOperation(operation['id']!, 5, DateTime(2026, 1, 1));

    await source.retryFailedOperations(5);

    final resetOperation = (await source.pendingOperations()).single;
    expect(resetOperation['attempts'], 0);
    expect(resetOperation['nextRetryAt'], isNull);
    expect(
      Contact.fromJson(
        jsonDecode(resetOperation['payload']! as String)
            as Map<String, dynamic>,
      ).syncStatus,
      ContactSyncStatus.pending,
    );
    expect(
      (await source.loadContacts()).single.syncStatus,
      ContactSyncStatus.pending,
    );
  });

  test('remote upsert preserves a pending local edit', () async {
    final source = await createSource();
    final pending = contact.copyWith(
      firstName: 'Local edit',
      syncStatus: ContactSyncStatus.pending,
    );
    await source.saveAndEnqueue('update', pending);

    await source.upsertRemoteContact(
      contact.copyWith(firstName: 'Server value'),
    );

    expect((await source.loadContacts()).single, pending);
    expect((await source.pendingOperations()).single['action'], 'update');
  });

  test('remote upsert preserves a failed queued contact', () async {
    final source = await createSource();
    final pending = contact.copyWith(
      firstName: 'Local edit',
      syncStatus: ContactSyncStatus.failed,
    );
    await source.saveAndEnqueue('update', pending);
    final operation = (await source.pendingOperations()).single;
    await source.failOperation(operation['id']!, 5, DateTime(2026, 1, 1));
    await source.markSyncStatus(contact.id, ContactSyncStatus.failed);

    await source.upsertRemoteContact(
      contact.copyWith(firstName: 'Server value'),
    );

    expect((await source.loadContacts()).single.firstName, 'Local edit');
    expect(
      (await source.loadContacts()).single.syncStatus,
      ContactSyncStatus.failed,
    );
  });

  test('remote upsert does not resurrect a queued delete', () async {
    final source = await createSource();
    await source.enqueue('delete', contact);

    await source.upsertRemoteContact(contact);

    expect(await source.loadContacts(), isEmpty);
    expect((await source.pendingOperations()).single['action'], 'delete');
  });

  test(
    'remote upsert refreshes synced data and inserts missing contacts',
    () async {
      final source = await createSource();
      await source.saveContact(contact);
      final updated = contact.copyWith(firstName: 'Grace');
      final inserted = contact.copyWith(id: 'api_2', firstName: 'Katherine');

      await source.upsertRemoteContact(updated);
      await source.upsertRemoteContact(inserted);

      final contacts = await source.loadContacts();
      expect(contacts.map((item) => item.firstName), ['Grace', 'Katherine']);
      expect(
        contacts.every((item) => item.syncStatus == ContactSyncStatus.synced),
        isTrue,
      );
    },
  );

  test(
    'repeated edits replace one local contact and compact to one queue item',
    () async {
      final source = await createSource();
      await source.saveAndEnqueue('update', contact);
      final updated = contact.copyWith(firstName: 'Grace');
      await source.saveAndEnqueue('update', updated);

      expect(await source.loadContacts(), hasLength(1));
      expect((await source.loadContacts()).single.firstName, 'Grace');
      final operations = await source.pendingOperations();
      expect(operations, hasLength(1));
      expect(operations.single['action'], 'update');
      final payload = Contact.fromJson(
        jsonDecode(operations.single['payload']! as String)
            as Map<String, dynamic>,
      );
      expect(payload.firstName, 'Grace');
    },
  );

  test('replacing an id keeps both contacts when the id is already taken',
      () async {
    final source = await createSource();
    const first = Contact(
      id: 'api_209',
      firstName: 'First',
      lastName: 'Saved',
    );
    const second = Contact(
      id: 'local_2',
      firstName: 'Second',
      lastName: 'Saved',
      createdLocally: true,
    );
    await source.saveContact(first);
    await source.saveContact(second);

    await source.replaceContactId('local_2', second.copyWith(id: 'api_209'));

    final contacts = await source.loadContacts();
    expect(contacts, hasLength(2));
    expect(contacts.singleWhere((item) => item.id == 'api_209').firstName,
        'First');
    expect(contacts.singleWhere((item) => item.id == 'local_2').firstName,
        'Second');
  });

  test('replacing an id adopts an unused server id', () async {
    final source = await createSource();
    const local = Contact(
      id: 'local_1',
      firstName: 'Ada',
      lastName: 'Lovelace',
      createdLocally: true,
    );
    await source.saveContact(local);

    await source.replaceContactId(
      'local_1',
      local.copyWith(id: 'api_99', syncStatus: ContactSyncStatus.synced),
    );

    final contacts = await source.loadContacts();
    expect(contacts.single.id, 'api_99');
    expect(contacts.single.syncStatus, ContactSyncStatus.synced);
  });

  test('compacts create/edit, create/delete, and edit/delete', () async {
    final source = await createSource();
    await source.enqueue('create', contact);
    await source.enqueue('update', contact.copyWith(firstName: 'Grace'));
    var rows = await source.pendingOperations();
    expect(rows, hasLength(1));
    final merged = Contact.fromJson(
      jsonDecode(rows.single['payload']! as String) as Map<String, dynamic>,
    );
    expect(merged.firstName, 'Grace');

    await source.enqueue('delete', contact);
    expect(await source.pendingOperations(), isEmpty);

    await source.enqueue('update', contact);
    await source.enqueue('delete', contact);
    rows = await source.pendingOperations();
    expect(rows.single['action'], 'delete');
  });
}
