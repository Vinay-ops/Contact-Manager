import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../domain/data_sources.dart';
import '../models/contact.dart';
import 'contact_errors.dart';

final class SqliteContactLocalDataSource implements ContactLocalDataSource {
  SqliteContactLocalDataSource({this._database});
  Database? _database;

  Future<Database> get database async => _database ??= await openDatabase(
    p.join(await getDatabasesPath(), 'contacts_manager.db'),
    version: 3,
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE contacts (id TEXT PRIMARY KEY, payload TEXT NOT NULL)',
      );
      await db.execute(
        'CREATE TABLE queue (id INTEGER PRIMARY KEY AUTOINCREMENT, contactId TEXT, action TEXT, payload TEXT, attempts INTEGER DEFAULT 0, nextRetryAt INTEGER)',
      );
    },
    onUpgrade: (db, oldVersion, _) async {
      if (oldVersion < 2) {
        await db.execute(
          'ALTER TABLE queue ADD COLUMN attempts INTEGER DEFAULT 0',
        );
      }
      if (oldVersion < 3) {
        await db.execute('ALTER TABLE queue ADD COLUMN nextRetryAt INTEGER');
      }
    },
  );

  @override
  Future<List<Contact>> loadContacts() async {
    try {
      final rows = await (await database).query('contacts');
      return rows
          .map(
            (row) => Contact.fromJson(
              jsonDecode(row['payload']! as String) as Map<String, dynamic>,
            ),
          )
          .toList();
    } catch (error) {
      throw ContactStorageException(
        'Saved contacts could not be opened.',
        cause: error,
      );
    }
  }

  @override
  Future<List<Contact>> loadContactsPage({
    required int skip,
    required int limit,
  }) async {
    try {
      final rows = await (await database).query(
        'contacts',
        orderBy: 'rowid ASC',
        limit: limit,
        offset: skip,
      );
      return rows
          .map(
            (row) => Contact.fromJson(
              jsonDecode(row['payload']! as String) as Map<String, dynamic>,
            ),
          )
          .toList();
    } catch (error) {
      throw ContactStorageException(
        'Saved contacts could not be opened.',
        cause: error,
      );
    }
  }

  @override
  Future<void> upsertRemoteContact(Contact contact) async {
    final db = await database;
    await db.transaction((transaction) async {
      final queued = await transaction.query(
        'queue',
        where: 'contactId=?',
        whereArgs: [contact.id],
        limit: 1,
      );
      if (queued.isNotEmpty) return;

      final rows = await transaction.query(
        'contacts',
        where: 'id=?',
        whereArgs: [contact.id],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        final existing = Contact.fromJson(
          jsonDecode(rows.single['payload']! as String) as Map<String, dynamic>,
        );
        if (existing.syncStatus != ContactSyncStatus.synced) {
          return;
        }
        await transaction.update(
          'contacts',
          {
            'payload': jsonEncode(
              contact.copyWith(syncStatus: ContactSyncStatus.synced).toJson(),
            ),
          },
          where: 'id=?',
          whereArgs: [contact.id],
        );
        return;
      }

      await transaction.insert('contacts', {
        'id': contact.id,
        'payload': jsonEncode(
          contact.copyWith(syncStatus: ContactSyncStatus.synced).toJson(),
        ),
      });
    });
  }

  @override
  Future<void> saveContact(Contact contact) async => (await database).insert(
    'contacts',
    {'id': contact.id, 'payload': jsonEncode(contact.toJson())},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  @override
  Future<void> saveAndEnqueue(String action, Contact contact) async {
    final db = await database;
    await db.transaction((transaction) async {
      await transaction.insert('contacts', {
        'id': contact.id,
        'payload': jsonEncode(contact.toJson()),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await _enqueue(transaction, action, contact);
    });
  }

  @override
  Future<void> deleteAndEnqueue(Contact contact) async {
    final db = await database;
    await db.transaction((transaction) async {
      await _enqueue(transaction, 'delete', contact);
      await transaction.delete(
        'contacts',
        where: 'id=?',
        whereArgs: [contact.id],
      );
    });
  }

  @override
  Future<void> deleteContact(String id) async =>
      (await database).delete('contacts', where: 'id=?', whereArgs: [id]);

  @override
  Future<List<Map<String, Object?>>> pendingOperations() async =>
      (await database).query('queue', orderBy: 'id ASC');

  @override
  Future<void> enqueue(String action, Contact contact) async =>
      _enqueue(await database, action, contact);

  Future<void> _enqueue(
    DatabaseExecutor db,
    String action,
    Contact contact,
  ) async {
    final rows = await db.query(
      'queue',
      where: 'contactId=?',
      whereArgs: [contact.id],
      orderBy: 'id ASC',
    );
    if (rows.isNotEmpty) {
      final previous = rows.first['action'] as String;
      if (previous == 'create' && action == 'delete') {
        await db.delete('queue', where: 'contactId=?', whereArgs: [contact.id]);
        return;
      }
      await db.update(
        'queue',
        {
          'action': action == 'delete' ? 'delete' : previous,
          'payload': jsonEncode(contact.toJson()),
          'nextRetryAt': null,
        },
        where: 'id=?',
        whereArgs: [rows.first['id']],
      );
      return;
    }
    await db.insert('queue', {
      'contactId': contact.id,
      'action': action,
      'payload': jsonEncode(contact.toJson()),
      'attempts': 0,
      'nextRetryAt': null,
    });
  }

  @override
  Future<void> completeOperation(Object id) async =>
      (await database).delete('queue', where: 'id=?', whereArgs: [id]);

  @override
  Future<void> failOperation(
    Object id,
    int retryCount,
    DateTime nextRetryAt,
  ) async => (await database).update(
    'queue',
    {'attempts': retryCount, 'nextRetryAt': nextRetryAt.millisecondsSinceEpoch},
    where: 'id=?',
    whereArgs: [id],
  );

  @override
  Future<void> retryFailedOperations(int maxAttempts) async {
    final db = await database;
    await db.transaction((transaction) async {
      final rows = await transaction.query(
        'queue',
        where: 'attempts >= ?',
        whereArgs: [maxAttempts],
      );
      for (final row in rows) {
        final contact = Contact.fromJson(
          jsonDecode(row['payload']! as String) as Map<String, dynamic>,
        ).copyWith(syncStatus: ContactSyncStatus.pending);
        await transaction.update(
          'queue',
          {
            'payload': jsonEncode(contact.toJson()),
            'attempts': 0,
            'nextRetryAt': null,
          },
          where: 'id=?',
          whereArgs: [row['id']],
        );
        await transaction.update(
          'contacts',
          {'payload': jsonEncode(contact.toJson())},
          where: 'id=?',
          whereArgs: [contact.id],
        );
      }
    });
  }

  @override
  Future<void> markSyncStatus(
    String contactId,
    ContactSyncStatus status,
  ) async {
    final db = await database;
    final rows = await db.query(
      'contacts',
      where: 'id=?',
      whereArgs: [contactId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final contact = Contact.fromJson(
      jsonDecode(rows.single['payload']! as String) as Map<String, dynamic>,
    );
    await saveContact(contact.copyWith(syncStatus: status));
  }

  @override
  Future<void> replaceContactId(String oldId, Contact contact) async {
    final db = await database;
    if (contact.id != oldId) {
      final clash = await db.query(
        'contacts',
        where: 'id=?',
        whereArgs: [contact.id],
        limit: 1,
      );
      if (clash.isNotEmpty) {
        // A server-generated id can already belong to another contact (the
        // mock backend answers every create with the same id). Adopting it
        // here would overwrite that contact, so keep the locally unique id.
        await db.update(
          'contacts',
          {'payload': jsonEncode(contact.copyWith(id: oldId).toJson())},
          where: 'id=?',
          whereArgs: [oldId],
        );
        return;
      }
    }
    await db.delete('contacts', where: 'id=?', whereArgs: [oldId]);
    await saveContact(contact);
  }
}

final class DummyJsonContactRemoteDataSource
    implements ContactRemoteDataSource {
  DummyJsonContactRemoteDataSource({http.Client? client})
    : _client = client ?? http.Client();
  final http.Client _client;
  static const _base = 'https://dummyjson.com/users';

  Contact _map(Map<String, dynamic> user) {
    final company = user['company'] as Map?;
    final address = user['address'] as Map?;
    return Contact(
      id: 'api_${user['id']}',
      firstName: '${user['firstName'] ?? ''}',
      lastName: '${user['lastName'] ?? ''}',
      email: '${user['email'] ?? ''}',
      phone: '${user['phone'] ?? ''}',
      company: '${company?['name'] ?? ''}',
      jobTitle: '${company?['title'] ?? ''}',
      address: '${address?['address'] ?? ''}',
      photoUrl: user['image'] as String?,
    );
  }

  Future<http.Response> _request(
    Future<http.Response> Function() request, {
    bool allowNotFound = false,
  }) async {
    try {
      final response = await request().timeout(const Duration(seconds: 8));
      developer.log('HTTP ${response.statusCode}', name: 'contacts.http');
      if ((response.statusCode < 200 || response.statusCode >= 300) &&
          !(allowNotFound && response.statusCode == 404)) {
        throw ServerFailure('Contacts are temporarily unavailable.');
      }
      return response;
    } on TimeoutException catch (error) {
      throw TimeoutFailure('The contacts service timed out.', cause: error);
    } on ContactDataException {
      rethrow;
    } catch (error) {
      throw NetworkFailure(
        'We could not connect to the contacts service.',
        cause: error,
      );
    }
  }

  @override
  Future<List<Contact>> fetchPage({required int skip, int limit = 20}) async {
    final response = await _request(
      () => _client.get(Uri.parse('$_base?limit=$limit&skip=$skip')),
    );
    final users =
        (jsonDecode(response.body) as Map<String, dynamic>)['users'] as List;
    return users.map((item) => _map(item as Map<String, dynamic>)).toList();
  }

  @override
  Future<List<Contact>> search(String query) async {
    final response = await _request(
      () => _client.get(
        Uri.parse('$_base/search?q=${Uri.encodeQueryComponent(query)}'),
      ),
    );
    final users =
        (jsonDecode(response.body) as Map<String, dynamic>)['users'] as List;
    return users.map((item) => _map(item as Map<String, dynamic>)).toList();
  }

  Future<Contact?> _mutate(String action, Contact contact) async {
    final uri = action == 'create'
        ? Uri.parse('$_base/add')
        : Uri.parse('$_base/${contact.id.replaceFirst('api_', '')}');
    final response = await _request(
      () => action == 'delete'
          ? _client.delete(uri)
          : action == 'create'
          ? _client.post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(contact.toJson()),
            )
          : _client.put(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(contact.toJson()),
            ),
      allowNotFound: contact.createdLocally && action != 'create',
    );
    if (action != 'create' || response.body.isEmpty) return null;
    final json = jsonDecode(response.body);
    if (json is! Map<String, dynamic> || json['id'] == null) return null;
    return contact.copyWith(id: 'api_${json['id']}');
  }

  @override
  Future<Contact?> create(Contact contact) => _mutate('create', contact);
  @override
  Future<void> update(Contact contact) => _mutate('update', contact);
  @override
  Future<void> delete(Contact contact) => _mutate('delete', contact);
}

final class DeviceConnectivityService implements ConnectivityService {
  DeviceConnectivityService({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();
  final Connectivity _connectivity;
  @override
  Future<bool> get isOnline async => (await _connectivity.checkConnectivity())
      .any((result) => result != ConnectivityResult.none);
  @override
  Stream<bool> get changes => _connectivity.onConnectivityChanged.map(
    (results) => results.any((result) => result != ConnectivityResult.none),
  );
}
