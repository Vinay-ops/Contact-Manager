import 'dart:async';
import 'dart:convert';

import '../domain/data_sources.dart';
import '../models/contact.dart';

abstract interface class SyncQueue {
  Future<void> enqueue(String action, Contact contact);
  Future<void> retryFailed();
  Future<void> flush();
  Stream<SyncQueueEvent> get events;
}

final class PersistentSyncQueue implements SyncQueue {
  static const maxAttempts = 5;
  static const maxBackoff = Duration(minutes: 15);
  PersistentSyncQueue(this.local, this.remote, this.connectivity, {DateTime Function()? now}) : _now = now ?? DateTime.now;
  final ContactLocalDataSource local;
  final ContactRemoteDataSource remote;
  final ConnectivityService connectivity;
  final DateTime Function() _now;
  final _events = StreamController<SyncQueueEvent>.broadcast();

  @override
  Stream<SyncQueueEvent> get events => _events.stream;
  @override Future<void> enqueue(String action, Contact contact) => local.enqueue(action, contact);
  @override Future<void> retryFailed() => local.retryFailedOperations(maxAttempts);
  @override Future<void> flush() async {
    if (!await connectivity.isOnline) return;
    final now = _now();
    for (final row in await local.pendingOperations()) {
      final retryAt = row['nextRetryAt'] as int?;
      if (retryAt != null && DateTime.fromMillisecondsSinceEpoch(retryAt).isAfter(now)) continue;
      final contact = Contact.fromJson(jsonDecode(row['payload']! as String) as Map<String, dynamic>);
      final retryCount = (row['attempts'] as int?) ?? 0;
      if (retryCount >= maxAttempts) continue;
      try {
        Contact? serverContact;
        switch (row['action']) {
          case 'create': serverContact = await remote.create(contact);
          case 'update': await remote.update(contact);
          case 'delete': await remote.delete(contact);
        }
        if (serverContact != null && serverContact.id != contact.id) {
          await local.replaceContactId(contact.id, serverContact.copyWith(syncStatus: ContactSyncStatus.synced));
        } else {
          await local.markSyncStatus(contact.id, ContactSyncStatus.synced);
        }
        await local.completeOperation(row['id']!);
        _events.add(SyncQueueEvent(
          contact: contact,
          status: ContactSyncStatus.synced,
          description: switch (row['action']) {
            'create' => 'Contact synced to the cloud.',
            'delete' => 'Deletion synced to the cloud.',
            _ => 'Profile update synced to the cloud.',
          },
        ));
      } catch (_) {
        final nextRetryCount = retryCount + 1;
        if (nextRetryCount >= maxAttempts) {
          await local.markSyncStatus(contact.id, ContactSyncStatus.failed);
        }
        _events.add(SyncQueueEvent(
          contact: contact,
          status: nextRetryCount >= maxAttempts
              ? ContactSyncStatus.failed
              : ContactSyncStatus.pending,
          description: nextRetryCount >= maxAttempts
              ? 'Sync failed after the maximum number of attempts.'
              : 'Sync attempt failed; it will be retried automatically.',
        ));
        final exponent = nextRetryCount.clamp(0, 10);
        final delay = Duration(milliseconds: 300 * (1 << exponent));
        await local.failOperation(row['id']!, nextRetryCount, _now().add(delay > maxBackoff ? maxBackoff : delay));
        if (!await connectivity.isOnline) return;
      }
    }
  }
}
