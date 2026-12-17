import '../models/contact.dart';
import 'data_sources.dart';

abstract interface class ContactRepository {
  Future<List<Contact>> loadLocal();
  Future<ContactPageResult> fetchPage({required int skip, int limit = 20});
  Future<List<Contact>> search(String query);
  Future<void> save(Contact contact);
  Future<void> saveAndEnqueue(String action, Contact contact);
  Future<void> deleteAndEnqueue(Contact contact);
  Future<void> remove(String id);
  Future<void> enqueue(String action, Contact contact);
  Future<List<Map<String, Object?>>> pendingOperations();
  Future<void> completeOperation(Object id);
  Future<void> failOperation(Object id, int attempts);
  Future<void> retryFailedOperations();
  Future<void> syncPending();
  Future<bool> get isOnline;
  Stream<bool> get connectivityChanges;
  Stream<SyncQueueEvent> get syncEvents;
}

final class ContactPageResult {
  const ContactPageResult({required this.contacts, this.failure});

  final List<Contact> contacts;
  final Object? failure;

  bool get hasFailure => failure != null;
}

abstract interface class OfflineContactRepository
    implements ContactRepository {}
