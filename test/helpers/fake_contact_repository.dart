import 'dart:async';

import 'package:contacts_manager/domain/contact_repository.dart';
import 'package:contacts_manager/domain/data_sources.dart';
import 'package:contacts_manager/models/contact.dart';

final class FakeContactRepository implements ContactRepository {
  FakeContactRepository({this._online = true, this.autoSync = true});

  final _contacts = <String, Contact>{};
  final _connectivity = StreamController<bool>.broadcast();
  final _events = StreamController<SyncQueueEvent>.broadcast();
  final bool autoSync;
  bool _online;
  Object? saveError;
  Future<void> Function()? beforeSave;
  Object? deleteError;
  Future<void> Function()? beforeDelete;
  Future<ContactPageResult> Function({required int skip, int limit})?
  fetchPageHandler;
  int mutationCount = 0;

  bool get online => _online;
  set online(bool value) {
    if (_online == value) return;
    _online = value;
    _connectivity.add(value);
  }

  @override
  Future<List<Contact>> loadLocal() async => _contacts.values.toList();

  @override
  Future<ContactPageResult> fetchPage({
    required int skip,
    int limit = 20,
  }) async {
    late final ContactPageResult result;
    try {
      result =
          await fetchPageHandler?.call(skip: skip, limit: limit) ??
          const ContactPageResult(contacts: []);
    } on Object catch (failure) {
      final contacts = await loadLocal();
      return ContactPageResult(
        contacts: contacts.skip(skip).take(limit).toList(),
        failure: failure,
      );
    }
    if (!result.hasFailure) {
      cacheRemoteContacts(result.contacts);
    }
    return result;
  }

  void cacheRemoteContacts(Iterable<Contact> contacts) {
    for (final contact in contacts) {
      final existing = _contacts[contact.id];
      if (existing == null || existing.syncStatus == ContactSyncStatus.synced) {
        _contacts[contact.id] = contact;
      }
    }
  }

  @override
  Future<List<Contact>> search(String query) async {
    final value = query.trim().toLowerCase();
    return (await loadLocal())
        .where(
          (contact) =>
              contact.fullName.toLowerCase().contains(value) ||
              contact.email.toLowerCase().contains(value) ||
              contact.phone.toLowerCase().contains(value),
        )
        .toList();
  }

  @override
  Future<void> save(Contact contact) async {
    _contacts[contact.id] = contact.copyWith(
      syncStatus: ContactSyncStatus.pending,
    );
  }

  @override
  Future<void> saveAndEnqueue(String action, Contact contact) async {
    mutationCount++;
    await beforeSave?.call();
    if (saveError != null) throw saveError!;
    if (action == 'delete') {
      _contacts.remove(contact.id);
    } else {
      _contacts[contact.id] = contact.copyWith(
        syncStatus: ContactSyncStatus.pending,
      );
    }
  }

  @override
  Future<void> deleteAndEnqueue(Contact contact) async {
    await beforeDelete?.call();
    if (deleteError != null) throw deleteError!;
    _contacts.remove(contact.id);
  }

  @override
  Future<void> remove(String id) async {
    final contact = _contacts[id];
    if (contact != null) {
      _contacts[id] = contact.copyWith(syncStatus: ContactSyncStatus.pending);
    }
    _contacts.remove(id);
  }

  @override
  Future<void> enqueue(String action, Contact contact) async {
    if (action == 'delete') {
      _contacts.remove(contact.id);
    } else {
      _contacts[contact.id] = contact.copyWith(
        syncStatus: ContactSyncStatus.pending,
      );
    }
  }

  @override
  Future<List<Map<String, Object?>>> pendingOperations() async => const [];

  @override
  Future<void> completeOperation(Object id) async {}

  @override
  Future<void> failOperation(Object id, int attempts) async {}

  @override
  Future<void> retryFailedOperations() async {
    for (final entry in _contacts.entries.toList()) {
      if (entry.value.syncStatus == ContactSyncStatus.failed) {
        _contacts[entry.key] = entry.value.copyWith(
          syncStatus: ContactSyncStatus.pending,
        );
      }
    }
  }

  Future<void> markSyncStatus(
    String contactId,
    ContactSyncStatus status,
  ) async {
    final contact = _contacts[contactId];
    if (contact != null) {
      _contacts[contactId] = contact.copyWith(syncStatus: status);
    }
  }

  Future<void> replaceContactId(String oldId, Contact contact) async {
    _contacts.remove(oldId);
    _contacts[contact.id] = contact;
  }

  @override
  Future<void> syncPending() async {
    if (!_online || !autoSync) return;
    for (final entry in _contacts.entries.toList()) {
      _contacts[entry.key] = entry.value.copyWith(
        syncStatus: ContactSyncStatus.synced,
      );
    }
  }

  @override
  Future<bool> get isOnline async => _online;

  @override
  Stream<bool> get connectivityChanges => _connectivity.stream;

  @override
  Stream<SyncQueueEvent> get syncEvents => _events.stream;

  Future<void> dispose() async {
    await _connectivity.close();
    await _events.close();
  }
}
