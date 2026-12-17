import '../contact_repository.dart';
import '../data_sources.dart';

final class SyncPending {
  const SyncPending(this.repository);
  final ContactRepository repository;
  Future<void> call({bool retryFailed = false}) async {
    if (retryFailed) await repository.retryFailedOperations();
    await repository.syncPending();
  }
  Future<bool> get isOnline => repository.isOnline;
  Stream<bool> get connectivityChanges => repository.connectivityChanges;
  Stream<SyncQueueEvent> get events => repository.syncEvents;
}
