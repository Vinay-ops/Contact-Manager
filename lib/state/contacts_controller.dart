import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../domain/contact_repository.dart';
import '../models/contact.dart';

/// Offline-first application service. Widgets only observe this interface.
class ContactsController extends ChangeNotifier implements ContactRepository {
  final _contacts = <Contact>[];
  final _syncLogs = <SyncLogEntry>[];
  Database? _db;
  StreamSubscription<List<ConnectivityResult>>? _network;
  Timer? _debounce;
  String _searchQuery = '';
  ConnectivityStatus _connectivity = ConnectivityStatus.online;
  String? _apiErrorMessage;
  DateTime? _lastSyncedAt;
  bool _isSyncing = false;
  bool _isInitializing = true;
  int _skip = 0;
  bool _hasMore = true;
  ContactSortOption _sortOption = ContactSortOption.name;
  ContactsController() {
    _initialize();
  }
  UnmodifiableListView<Contact> get contacts => UnmodifiableListView(_contacts);
  UnmodifiableListView<SyncLogEntry> get syncLogs =>
      UnmodifiableListView(_syncLogs);
  String get searchQuery => _searchQuery;
  ConnectivityStatus get connectivity => _connectivity;
  bool get isOffline => _connectivity == ConnectivityStatus.offline;
  String? get apiErrorMessage => _apiErrorMessage;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  bool get isSyncing => _isSyncing;
  bool get isInitializing => _isInitializing;
  int get totalCount => _contacts.length;
  ContactSortOption get sortOption => _sortOption;
  int get pendingCount => _syncLogs
      .where(
        (e) =>
            e.status == ContactSyncStatus.pending ||
            e.status == ContactSyncStatus.syncing,
      )
      .length;
  int get failedCount =>
      _syncLogs.where((e) => e.status == ContactSyncStatus.failed).length;
  List<Contact> get filteredContacts {
    final q = _searchQuery.trim().toLowerCase();
    final r = _contacts
        .where(
          (c) =>
              q.isEmpty ||
              c.fullName.toLowerCase().contains(q) ||
              c.email.toLowerCase().contains(q) ||
              c.phone.toLowerCase().contains(q),
        )
        .toList();
    r.sort((a, b) {
      if (_sortOption == ContactSortOption.email) {
        return a.email.toLowerCase().compareTo(b.email.toLowerCase());
      }
      return a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase());
    });
    return r;
  }

  Map<String, List<Contact>> get groupedContacts {
    final m = <String, List<Contact>>{};
    for (final c in filteredContacts) {
      m.putIfAbsent(c.sortGroupKey, () => []).add(c);
    }
    return m;
  }

  void setSearchQuery(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _searchQuery = q;
      notifyListeners();
    });
  }

  void setSortOption(ContactSortOption option) {
    if (_sortOption == option) return;
    _sortOption = option;
    notifyListeners();
  }

  void setConnectivity(ConnectivityStatus s) {
    if (_connectivity == s) return;
    _connectivity = s;
    notifyListeners();
    if (s == ConnectivityStatus.online) retrySync();
  }

  void setApiError(String? s) {
    _apiErrorMessage = s;
    notifyListeners();
  }

  void clearApiError() => setApiError(null);
  Contact? findById(String id) {
    for (final c in _contacts) {
      if (c.id == id) return c;
    }
    return null;
  }

  @override
  Future<List<Contact>> loadLocal() async => List<Contact>.from(_contacts);

  @override
  Future<List<Contact>> fetchPage({required int skip, int limit = 20}) async {
    final before = _contacts.length;
    if (_skip != skip) _skip = skip;
    await _fetchPage();
    return _contacts.skip(before).take(limit).toList();
  }

  @override
  Future<void> save(Contact contact) async => _save(contact);

  @override
  Future<void> remove(String id) async {
    await _db?.delete('contacts', where: 'id=?', whereArgs: [id]);
  }

  @override
  Future<void> enqueue(String action, Contact contact) async =>
      _queue(action, contact);

  @override
  Future<List<Map<String, Object?>>> pendingOperations() async {
    final rows =
        await _db?.query('queue', orderBy: 'id ASC') ??
        <Map<String, Object?>>[];
    return rows;
  }

  @override
  Future<void> completeOperation(Object id) async {
    await _db?.delete('queue', where: 'id=?', whereArgs: [id]);
  }

  @override
  Future<void> failOperation(Object id, int attempts) async {
    await _db?.update(
      'queue',
      {'attempts': attempts},
      where: 'id=?',
      whereArgs: [id],
    );
  }

  Future<void> _initialize() async {
    try {
      _db = await openDatabase(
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
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await db.execute(
              'ALTER TABLE queue ADD COLUMN attempts INTEGER DEFAULT 0',
            );
          }
        },
      );
      await _loadLocal();
    } catch (_) {}
    _network = Connectivity().onConnectivityChanged.listen((r) {
      final online = r.any((x) => x != ConnectivityResult.none);
      setConnectivity(
        online ? ConnectivityStatus.online : ConnectivityStatus.offline,
      );
    });
    if (!isOffline) await refresh();
    _isInitializing = false;
    notifyListeners();
  }

  Future<void> _loadLocal() async {
    final rows = await _db?.query('contacts') ?? [];
    _contacts
      ..clear()
      ..addAll(
        rows.map(
          (r) => Contact.fromJson(
            jsonDecode(r['payload']! as String) as Map<String, dynamic>,
          ),
        ),
      );
    notifyListeners();
  }

  Future<void> _save(Contact c) async {
    await _db?.insert('contacts', {
      'id': c.id,
      'payload': jsonEncode(c.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> _queue(String action, Contact c) async {
    await _db?.insert('queue', {
      'contactId': c.id,
      'action': action,
      'payload': jsonEncode(c.toJson()),
    });
  }

  Future<void> refresh() async {
    _skip = 0;
    _hasMore = true;
    try {
      await _fetchPage();
      await retrySync();
    } catch (_) {
      _apiErrorMessage =
          'Could not reach the contacts service. Showing saved contacts.';
      notifyListeners();
    }
  }

  Future<void> loadNextPage() async {
    if (!_hasMore || isOffline) return;
    try {
      await _fetchPage();
    } catch (_) {
      setApiError(
        'We could not load more contacts right now. Please try again.',
      );
    }
  }

  Future<void> _fetchPage() async {
    final r = await http
        .get(Uri.parse('https://dummyjson.com/users?limit=20&skip=$_skip'))
        .timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) throw Exception();
    final d = jsonDecode(r.body) as Map<String, dynamic>;
    for (final x in d['users'] as List) {
      final u = x as Map<String, dynamic>;
      final company = u['company'] as Map?;
      final address = u['address'] as Map?;
      final c = Contact(
        id: 'api_${u['id']}',
        firstName: '${u['firstName'] ?? ''}',
        lastName: '${u['lastName'] ?? ''}',
        email: '${u['email'] ?? ''}',
        phone: '${u['phone'] ?? ''}',
        company: '${company?['name'] ?? ''}',
        jobTitle: '${company?['title'] ?? ''}',
        address: '${address?['address'] ?? ''}',
        photoUrl: u['image'] as String?,
      );
      if (findById(c.id) == null) {
        _contacts.add(c);
        await _save(c);
      }
    }
    _skip += (d['users'] as List).length;
    _hasMore = _skip < (d['total'] as int);
    _lastSyncedAt = DateTime.now();
    notifyListeners();
  }

  void _log(Contact c, String text, ContactSyncStatus s) => _syncLogs.insert(
    0,
    SyncLogEntry(
      id: 'log_${DateTime.now().microsecondsSinceEpoch}',
      contactName: c.fullName,
      description: text,
      status: s,
      timestamp: DateTime.now(),
    ),
  );
  void addContact(Contact c) {
    final s = c.copyWith(
      syncStatus: isOffline
          ? ContactSyncStatus.pending
          : ContactSyncStatus.synced,
    );
    _contacts.add(s);
    _save(s);
    if (isOffline) _queue('create', s);
    _log(s, isOffline ? 'New contact queued' : 'Contact created', s.syncStatus);
    notifyListeners();
    if (!isOffline) retrySync();
  }

  void updateContact(Contact c) {
    final i = _contacts.indexWhere((x) => x.id == c.id);
    if (i < 0) return;
    final s = c.copyWith(
      syncStatus: isOffline
          ? ContactSyncStatus.pending
          : ContactSyncStatus.synced,
    );
    _contacts[i] = s;
    _save(s);
    if (isOffline) _queue('update', s);
    _log(
      s,
      isOffline ? 'Profile update queued' : 'Profile details updated',
      s.syncStatus,
    );
    notifyListeners();
    if (!isOffline) retrySync();
  }

  void deleteContact(String id) {
    final i = _contacts.indexWhere((x) => x.id == id);
    if (i < 0) return;
    final c = _contacts.removeAt(i);
    if (isOffline) {
      _queue('delete', c);
    } else {
      _db?.delete('contacts', where: 'id=?', whereArgs: [id]);
    }
    _log(
      c,
      isOffline ? 'Deletion queued' : 'Contact deleted',
      isOffline ? ContactSyncStatus.pending : ContactSyncStatus.synced,
    );
    notifyListeners();
    if (!isOffline) retrySync();
  }

  Future<void> retrySync() async {
    if (isOffline || _isSyncing) return;
    _isSyncing = true;
    notifyListeners();
    final rows = await _db?.query('queue', orderBy: 'id ASC') ?? [];
    for (final row in rows) {
      try {
        final action = row['action'] as String;
        final id = row['contactId'];
        final attempts = (row['attempts'] as int?) ?? 0;
        if (attempts > 0) {
          await Future<void>.delayed(
            Duration(milliseconds: 300 * (1 << (attempts > 4 ? 4 : attempts))),
          );
        }
        final uri = Uri.parse(
          'https://dummyjson.com/users${action == 'create' ? '/add' : '/$id'}',
        );
        final body = row['payload'] as String;
        final response = action == 'delete'
            ? await http.delete(uri).timeout(const Duration(seconds: 8))
            : action == 'create'
            ? await http
                  .post(
                    uri,
                    headers: {'Content-Type': 'application/json'},
                    body: body,
                  )
                  .timeout(const Duration(seconds: 8))
            : await http
                  .put(
                    uri,
                    headers: {'Content-Type': 'application/json'},
                    body: body,
                  )
                  .timeout(const Duration(seconds: 8));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          await _db?.delete('queue', where: 'id=?', whereArgs: [row['id']]);
          final contactIndex = _contacts.indexWhere((c) => c.id == id);
          if (contactIndex >= 0) {
            _contacts[contactIndex] = _contacts[contactIndex].copyWith(
              syncStatus: ContactSyncStatus.synced,
            );
            await _save(_contacts[contactIndex]);
          }
        } else {
          await _db?.update(
            'queue',
            {'attempts': attempts + 1},
            where: 'id=?',
            whereArgs: [row['id']],
          );
          _addSyncFailureLog(id);
          break;
        }
      } catch (_) {
        final attempts = (row['attempts'] as int?) ?? 0;
        await _db?.update(
          'queue',
          {'attempts': attempts + 1},
          where: 'id=?',
          whereArgs: [row['id']],
        );
        _addSyncFailureLog(row['contactId']);
        break;
      }
    }
    _isSyncing = false;
    _lastSyncedAt = DateTime.now();
    notifyListeners();
  }

  void _addSyncFailureLog(Object? id) {
    final contact = id == null ? null : findById('$id');
    _log(
      contact ?? const Contact(id: 'sync', firstName: 'Contact', lastName: ''),
      'Sync could not be completed. We will try again automatically.',
      ContactSyncStatus.failed,
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _network?.cancel();
    _db?.close();
    super.dispose();
  }
}
