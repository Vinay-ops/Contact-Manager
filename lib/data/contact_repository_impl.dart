import '../domain/contact_repository.dart';
import '../domain/data_sources.dart';
import '../models/contact.dart';
import 'sync_queue.dart';

final class ContactRepositoryImpl implements OfflineContactRepository {
  ContactRepositoryImpl({
    required this.local,
    required this.remote,
    required this.connectivity,
    required this.syncQueue,
  });
  final ContactLocalDataSource local;
  final ContactRemoteDataSource remote;
  final ConnectivityService connectivity;
  final SyncQueue syncQueue;

  @override
  Future<List<Contact>> loadLocal() => local.loadContacts();
  @override
  Future<ContactPageResult> fetchPage({
    required int skip,
    int limit = 20,
  }) async {
    if (!await connectivity.isOnline) {
      return ContactPageResult(
        contacts: await local.loadContactsPage(skip: skip, limit: limit),
      );
    }

    late final List<Contact> remoteContacts;
    try {
      remoteContacts = await remote.fetchPage(skip: skip, limit: limit);
    } catch (failure) {
      return ContactPageResult(
        contacts: await local.loadContactsPage(skip: skip, limit: limit),
        failure: failure,
      );
    }
    for (final contact in remoteContacts) {
      await local.upsertRemoteContact(contact);
    }
    return ContactPageResult(
      contacts: await local.loadContactsPage(skip: skip, limit: limit),
    );
  }

  @override
  Future<List<Contact>> search(String query) async {
    final value = query.trim().toLowerCase();
    if (value.isEmpty) return local.loadContacts();
    if (!await connectivity.isOnline) return _searchLocal(value);

    late final List<Contact> remoteContacts;
    try {
      remoteContacts = await remote.search(value);
    } catch (_) {
      return _searchLocal(value);
    }

    for (final contact in remoteContacts) {
      await local.upsertRemoteContact(contact);
    }
    return _searchLocal(value);
  }

  Future<List<Contact>> _searchLocal(String query) async {
    final value = query.trim().toLowerCase();
    final contacts = await local.loadContacts();
    return contacts
        .where(
          (contact) =>
              contact.fullName.toLowerCase().contains(value) ||
              contact.email.toLowerCase().contains(value) ||
              contact.phone.toLowerCase().contains(value),
        )
        .toList();
  }

  @override
  Future<void> save(Contact contact) => local.saveContact(contact);
  @override
  Future<void> saveAndEnqueue(String action, Contact contact) =>
      local.saveAndEnqueue(action, contact);
  @override
  Future<void> deleteAndEnqueue(Contact contact) =>
      local.deleteAndEnqueue(contact);
  @override
  Future<void> remove(String id) => local.deleteContact(id);
  @override
  Future<void> enqueue(String action, Contact contact) =>
      syncQueue.enqueue(action, contact);
  @override
  Future<List<Map<String, Object?>>> pendingOperations() =>
      local.pendingOperations();
  @override
  Future<void> completeOperation(Object id) => local.completeOperation(id);
  @override
  Future<void> failOperation(Object id, int attempts) =>
      local.failOperation(id, attempts, DateTime.now());
  @override
  Future<void> retryFailedOperations() => syncQueue.retryFailed();
  @override
  Future<void> syncPending() => syncQueue.flush();
  @override
  Future<bool> get isOnline => connectivity.isOnline;
  @override
  Stream<bool> get connectivityChanges => connectivity.changes;
  @override
  Stream<SyncQueueEvent> get syncEvents => syncQueue.events;
}
