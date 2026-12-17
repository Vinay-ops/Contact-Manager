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
          await db.execute('CREATE TABLE contacts (id TEXT PRIMARY KEY, payload TEXT NOT NULL)');
          await db.execute('CREATE TABLE queue (id INTEGER PRIMARY KEY AUTOINCREMENT, contactId TEXT, action TEXT, payload TEXT, attempts INTEGER DEFAULT 0, nextRetryAt INTEGER)');
        },
      ),
    );
    final source = SqliteContactLocalDataSource(database: database);
    addTearDown(() => database.close());
    return source;
  }

  const contact = Contact(id: 'local-1', firstName: 'Ada', lastName: 'Lovelace');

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

  test('compacts create/edit, create/delete, and edit/delete', () async {
    final source = await createSource();
    await source.enqueue('create', contact);
    await source.enqueue('update', contact.copyWith(firstName: 'Grace'));
    var rows = await source.pendingOperations();
    expect(rows, hasLength(1));
    final merged = Contact.fromJson(jsonDecode(rows.single['payload']! as String) as Map<String, dynamic>);
    expect(merged.firstName, 'Grace');

    await source.enqueue('delete', contact);
    expect(await source.pendingOperations(), isEmpty);

    await source.enqueue('update', contact);
    await source.enqueue('delete', contact);
    rows = await source.pendingOperations();
    expect(rows.single['action'], 'delete');
  });
}

