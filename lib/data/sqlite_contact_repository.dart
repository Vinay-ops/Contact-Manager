// ignore_for_file: prefer_initializing_formals

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../domain/contact_repository.dart';
import '../models/contact.dart';
import 'contact_errors.dart';

/// Concrete repository for SQLite persistence and the DummyJSON remote source.
/// It is independently mockable through [ContactRepository].
final class SqliteContactRepository implements ContactRepository {
  SqliteContactRepository({Database? database, http.Client? client})
    : _database = database,
      _client = client ?? http.Client();

  Database? _database;
  final http.Client _client;

  Future<Database> get _db async => _database ??= await openDatabase(
    p.join(await getDatabasesPath(), 'contacts_manager.db'),
    version: 2,
    onCreate: (db, _) async {
      await db.execute(
        'CREATE TABLE contacts (id TEXT PRIMARY KEY, payload TEXT NOT NULL)',
      );
      await db.execute(
        'CREATE TABLE queue (id INTEGER PRIMARY KEY AUTOINCREMENT, contactId TEXT, action TEXT, payload TEXT, attempts INTEGER DEFAULT 0)',
      );
    },
  );

  @override
  Future<List<Contact>> loadLocal() async {
    try {
      final rows = await (await _db).query('contacts');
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
  Future<List<Contact>> fetchPage({required int skip, int limit = 20}) async {
    try {
      final response = await _client
          .get(Uri.parse('https://dummyjson.com/users?limit=$limit&skip=$skip'))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw ContactNetworkException('Contacts are temporarily unavailable.');
      }
      final users =
          (jsonDecode(response.body) as Map<String, dynamic>)['users'] as List;
      return users.map((item) {
        final user = item as Map<String, dynamic>;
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
      }).toList();
    } catch (error) {
      if (error is ContactNetworkException) rethrow;
      throw ContactNetworkException(
        'We could not connect to the contacts service.',
        cause: error,
      );
    }
  }

  @override
  Future<void> save(Contact contact) async => (await _db).insert('contacts', {
    'id': contact.id,
    'payload': jsonEncode(contact.toJson()),
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> remove(String id) async =>
      (await _db).delete('contacts', where: 'id=?', whereArgs: [id]);

  @override
  Future<void> enqueue(String action, Contact contact) async =>
      (await _db).insert('queue', {
        'contactId': contact.id,
        'action': action,
        'payload': jsonEncode(contact.toJson()),
      });

  @override
  Future<List<Map<String, Object?>>> pendingOperations() async =>
      (await _db).query('queue', orderBy: 'id ASC');

  @override
  Future<void> completeOperation(Object id) async =>
      (await _db).delete('queue', where: 'id=?', whereArgs: [id]);

  @override
  Future<void> failOperation(Object id, int attempts) async => (await _db)
      .update('queue', {'attempts': attempts}, where: 'id=?', whereArgs: [id]);
}
