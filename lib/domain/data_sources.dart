import '../models/contact.dart';

abstract interface class ContactLocalDataSource {
  Future<List<Contact>> loadContacts();
  Future<List<Contact>> loadContactsPage({
    required int skip,
    required int limit,
  });
  Future<void> upsertRemoteContact(Contact contact);
  Future<void> saveContact(Contact contact);
  Future<void> saveAndEnqueue(String action, Contact contact);
  Future<void> deleteAndEnqueue(Contact contact);
  Future<void> deleteContact(String id);
  Future<List<Map<String, Object?>>> pendingOperations();
  Future<void> enqueue(String action, Contact contact);
  Future<void> completeOperation(Object id);
  Future<void> failOperation(Object id, int retryCount, DateTime nextRetryAt);
  Future<void> retryFailedOperations(int maxAttempts);
  Future<void> markSyncStatus(String contactId, ContactSyncStatus status);
  Future<void> replaceContactId(String oldId, Contact contact);
}

abstract interface class ContactRemoteDataSource {
  Future<List<Contact>> fetchPage({required int skip, int limit = 20});
  Future<List<Contact>> search(String query);
  Future<Contact?> create(Contact contact);
  Future<void> update(Contact contact);
  Future<void> delete(Contact contact);
}

abstract interface class ConnectivityService {
  Future<bool> get isOnline;
  Stream<bool> get changes;
}

final class SyncQueueEvent {
  const SyncQueueEvent({
    required this.contact,
    required this.status,
    required this.description,
  });
  final Contact contact;
  final ContactSyncStatus status;
  final String description;
}
