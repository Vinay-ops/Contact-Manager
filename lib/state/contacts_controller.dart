import 'dart:async';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../domain/usecases/create_contact.dart';
import '../domain/usecases/delete_contact.dart';
import '../domain/usecases/load_contacts_page.dart';
import '../domain/usecases/refresh_contacts.dart';
import '../domain/usecases/search_contacts.dart';
import '../domain/usecases/sync_pending.dart';
import '../domain/usecases/update_contact.dart';
import '../domain/data_sources.dart';
import '../models/contact.dart';
import 'default_contact_usecases.dart';

/// Presentation state only; persistence, networking and synchronization live in data.
class ContactsController extends ChangeNotifier {
  ContactsController({this.autoRefresh = true, ContactUseCases? useCases}) {
    final dependencies = useCases ?? createDefaultContactUseCases();
    _loadContactsPage = dependencies.loadContactsPage;
    _refreshContacts = dependencies.refreshContacts;
    _searchContacts = dependencies.searchContacts;
    _createContact = dependencies.createContact;
    _updateContact = dependencies.updateContact;
    _deleteContact = dependencies.deleteContact;
    _syncPending = dependencies.syncPending;
    _initialize();
  }
  final bool autoRefresh;
  late final LoadContactsPage _loadContactsPage;
  late final RefreshContacts _refreshContacts;
  late final SearchContacts _searchContacts;
  late final CreateContact _createContact;
  late final UpdateContact _updateContact;
  late final DeleteContact _deleteContact;
  late final SyncPending _syncPending;
  final _contacts = <Contact>[];
  final _syncLogs = <SyncLogEntry>[];
  StreamSubscription<bool>? _connectivitySubscription;
  StreamSubscription<SyncQueueEvent>? _syncEventsSubscription;
  Timer? _debounce;
  int _searchRequestId = 0;
  List<Contact>? _searchMatches;
  String _searchQuery = '';
  ConnectivityStatus _connectivity = ConnectivityStatus.online;
  String? _apiErrorMessage;
  DateTime? _lastSyncedAt;
  bool _isSyncing = false;
  bool _isInitializing = true;
  int _skip = 0;
  bool _hasMore = true;
  bool _isLoadingPage = false;
  ContactSortOption _sortOption = ContactSortOption.name;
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
  bool get isLoadingPage => _isLoadingPage;
  int get totalCount => _contacts.length;
  ContactSortOption get sortOption => _sortOption;
  int get pendingCount => _contacts
      .where(
        (c) =>
            c.syncStatus == ContactSyncStatus.pending ||
            c.syncStatus == ContactSyncStatus.syncing,
      )
      .length;
  int get failedCount =>
      _contacts.where((c) => c.syncStatus == ContactSyncStatus.failed).length;
  List<Contact> get filteredContacts {
    final q = _searchQuery.trim().toLowerCase();
    final source = q.isEmpty ? _contacts : (_searchMatches ?? _contacts);
    final result = q.isEmpty
        ? List<Contact>.from(source)
        : List<Contact>.from(source);
    result.sort(
      (a, b) => (_sortOption == ContactSortOption.email ? a.email : a.fullName)
          .toLowerCase()
          .compareTo(
            (_sortOption == ContactSortOption.email ? b.email : b.fullName)
                .toLowerCase(),
          ),
    );
    return result;
  }

  Map<String, List<Contact>> get groupedContacts {
    final groups = <String, List<Contact>>{};
    for (final c in filteredContacts) {
      groups.putIfAbsent(c.sortGroupKey, () => []).add(c);
    }
    return groups;
  }

  void setSearchQuery(String value) {
    _debounce?.cancel();
    final requestId = ++_searchRequestId;
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      _searchQuery = value;
      if (value.trim().isEmpty) {
        _searchMatches = null;
        notifyListeners();
        return;
      }
      final matches = await _searchContacts(value);
      if (requestId != _searchRequestId) return;
      _searchMatches = matches;
      notifyListeners();
    });
  }

  void setSortOption(ContactSortOption option) {
    if (_sortOption != option) {
      _sortOption = option;
      notifyListeners();
    }
  }

  void setConnectivity(ConnectivityStatus value) {
    _connectivity = value;
    notifyListeners();
    if (!isOffline) retrySync();
  }

  void setApiError(String? value) {
    _apiErrorMessage = value;
    notifyListeners();
  }

  void clearApiError() => setApiError(null);
  Contact? findById(String id) {
    for (final c in _contacts) {
      if (c.id == id) return c;
    }
    return null;
  }

  void _log(Contact contact, String description, ContactSyncStatus status) {
    _syncLogs.insert(
      0,
      SyncLogEntry(
        id: 'log_${DateTime.now().microsecondsSinceEpoch}',
        contactId: contact.id,
        contactName: contact.fullName,
        description: description,
        status: status,
        timestamp: DateTime.now(),
      ),
    );
  }

  /// Keeps the newest log entry for a contact in step with its live sync state
  /// instead of appending a duplicate row on every queue event.
  void _upsertSyncLog(
    Contact contact,
    String description,
    ContactSyncStatus status,
  ) {
    final index = _syncLogs.indexWhere(
      (entry) => entry.contactId == contact.id,
    );
    if (index >= 0) {
      _syncLogs[index] = _syncLogs[index].copyWith(
        description: description,
        status: status,
        timestamp: DateTime.now(),
      );
      return;
    }
    _log(contact, description, status);
  }

  Future<void> _initialize() async {
    try {
      _contacts
        ..clear()
        ..addAll(await _searchContacts(''));
    } catch (_) {
      // A first launch or a platform without an initialized SQLite driver
      // should still render the empty state instead of failing initialization.
      _contacts.clear();
    }
    final online = await _syncPending.isOnline.timeout(
      const Duration(seconds: 1),
      onTimeout: () => true,
    );
    _connectivity = online
        ? ConnectivityStatus.online
        : ConnectivityStatus.offline;
    _connectivitySubscription = _syncPending.connectivityChanges.listen((
      online,
    ) {
      _connectivity = online
          ? ConnectivityStatus.online
          : ConnectivityStatus.offline;
      notifyListeners();
      if (online) retrySync();
    });
    _syncEventsSubscription = _syncPending.events.listen(_recordSyncEvent);
    if (autoRefresh && !isOffline) await refresh();
    _isInitializing = false;
    notifyListeners();
  }

  void _recordSyncEvent(SyncQueueEvent event) {
    final index = _contacts.indexWhere(
      (contact) => contact.id == event.contact.id,
    );
    if (index >= 0) {
      _contacts[index] = _contacts[index].copyWith(syncStatus: event.status);
    }
    _upsertSyncLog(event.contact, event.description, event.status);
    notifyListeners();
  }

  Future<void> _reloadLocalContacts() async {
    final contacts = await _searchContacts('');
    _contacts
      ..clear()
      ..addAll(contacts);
    final query = _searchQuery.trim().toLowerCase();
    _searchMatches = query.isEmpty
        ? null
        : contacts
              .where(
                (contact) =>
                    contact.fullName.toLowerCase().contains(query) ||
                    contact.email.toLowerCase().contains(query) ||
                    contact.phone.toLowerCase().contains(query),
              )
              .toList();
  }

  Future<void> refresh() async {
    _skip = 0;
    _hasMore = true;
    try {
      final result = await _refreshContacts();
      _mergePage(result.contacts);
      if (result.hasFailure) {
        _apiErrorMessage =
            'Could not reach the contacts service. Showing saved contacts.';
      } else {
        _skip = result.contacts.length;
        _hasMore = result.contacts.length == 20;
        _apiErrorMessage = null;
      }
      await retrySync();
      notifyListeners();
    } catch (_) {
      _apiErrorMessage =
          'Could not reach the contacts service. Showing saved contacts.';
      notifyListeners();
    }
  }

  Future<void> loadNextPage() async {
    if (_searchQuery.trim().isNotEmpty ||
        !_hasMore ||
        _isLoadingPage ||
        _apiErrorMessage != null) {
      return;
    }
    _isLoadingPage = true;
    notifyListeners();
    try {
      await _fetchPage();
    } catch (_) {
      setApiError(
        'We could not load more contacts right now. Please try again.',
      );
    } finally {
      _isLoadingPage = false;
      notifyListeners();
    }
  }

  Future<void> retryNextPage() async {
    clearApiError();
    await loadNextPage();
  }

  void _mergePage(List<Contact> page) {
    for (final contact in page) {
      final index = _contacts.indexWhere((item) => item.id == contact.id);
      if (index < 0) {
        _contacts.add(contact);
      } else {
        _contacts[index] = contact;
      }
    }
  }

  Future<void> _fetchPage() async {
    final result = await _loadContactsPage(skip: _skip);
    _mergePage(result.contacts);
    if (result.hasFailure) {
      _apiErrorMessage =
          'We could not load more contacts right now. Please try again.';
    } else {
      _apiErrorMessage = null;
      _skip += result.contacts.length;
      _hasMore = result.contacts.length == 20;
      _lastSyncedAt = DateTime.now();
    }
    notifyListeners();
  }

  Future<void> addContact(Contact c) async {
    final localContact = await _createContact(
      c.copyWith(syncStatus: ContactSyncStatus.pending),
    );
    await _reloadLocalContacts();
    _log(
      localContact,
      isOffline ? 'New contact queued' : 'Contact created',
      ContactSyncStatus.pending,
    );
    notifyListeners();
    if (!isOffline) Timer.run(retrySync);
  }

  Future<void> updateContact(Contact c) async {
    final saved = c.copyWith(syncStatus: ContactSyncStatus.pending);
    await _updateContact(saved);
    await _reloadLocalContacts();
    _log(
      saved,
      isOffline ? 'Profile update queued' : 'Profile details updated',
      ContactSyncStatus.pending,
    );
    notifyListeners();
    if (!isOffline) Timer.run(retrySync);
  }

  Future<void> deleteContact(String id) async {
    final index = _contacts.indexWhere((item) => item.id == id);
    if (index < 0) return;
    final contact = _contacts.removeAt(index);
    notifyListeners();
    try {
      await _deleteContact(id);
    } catch (_) {
      if (findById(id) == null) {
        final restoreIndex = index > _contacts.length
            ? _contacts.length
            : index;
        _contacts.insert(restoreIndex, contact);
        notifyListeners();
      }
      rethrow;
    }
    _log(
      contact,
      isOffline ? 'Deletion queued' : 'Contact deleted',
      isOffline ? ContactSyncStatus.pending : ContactSyncStatus.synced,
    );
    notifyListeners();
    if (!isOffline) retrySync();
  }

  Future<void> retrySync({bool retryFailed = false}) async {
    if (isOffline || _isSyncing) return;
    _isSyncing = true;
    notifyListeners();
    try {
      await _syncPending(retryFailed: retryFailed);
      await _reloadLocalContacts();
    } finally {
      _isSyncing = false;
      _lastSyncedAt = DateTime.now();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _connectivitySubscription?.cancel();
    _syncEventsSubscription?.cancel();
    super.dispose();
  }
}
