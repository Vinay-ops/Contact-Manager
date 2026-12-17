import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:contacts_manager/data/sync_queue.dart';
import 'package:contacts_manager/data/contact_data_sources.dart';
import 'package:contacts_manager/domain/data_sources.dart';
import 'package:contacts_manager/models/contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:http/http.dart' as http;

class MockRemote extends Mock implements ContactRemoteDataSource {}
class MockConnectivity extends Mock implements ConnectivityService {}
class MockHttpClient extends Mock implements http.Client {}

final class QueueLocal implements ContactLocalDataSource {
  final contacts = <String, Contact>{};
  final queue = <Map<String, Object?>>[];
  int _id = 0;

  @override Future<List<Contact>> loadContacts() async => contacts.values.toList();
  @override Future<void> saveContact(Contact contact) async => contacts[contact.id] = contact;
  @override Future<void> saveAndEnqueue(String action, Contact contact) async {
    await saveContact(contact);
    await enqueue(action, contact);
  }
  @override Future<void> deleteAndEnqueue(Contact contact) async {
    await enqueue('delete', contact);
    await deleteContact(contact.id);
  }
  @override Future<void> deleteContact(String id) async => contacts.remove(id);
  @override Future<List<Map<String, Object?>>> pendingOperations() async => queue.map(Map<String, Object?>.from).toList();
  @override Future<void> completeOperation(Object id) async => queue.removeWhere((row) => row['id'] == id);
  @override Future<void> failOperation(Object id, int retryCount, DateTime nextRetryAt) async { final row = queue.firstWhere((item) => item['id'] == id); row['attempts'] = retryCount; row['nextRetryAt'] = nextRetryAt.millisecondsSinceEpoch; }
  @override Future<void> markSyncStatus(String id, ContactSyncStatus status) async { final c = contacts[id]; if (c != null) contacts[id] = c.copyWith(syncStatus: status); }
  @override Future<void> replaceContactId(String oldId, Contact contact) async { contacts.remove(oldId); contacts[contact.id] = contact; }

  @override
  Future<void> enqueue(String action, Contact contact) async {
    final existing = queue.where((row) => row['contactId'] == contact.id).toList();
    if (existing.isNotEmpty) {
      final row = existing.first;
      final previous = row['action'];
      if (previous == 'create' && action == 'delete') {
        queue.remove(row);
        return;
      }
      row['action'] = action == 'delete' ? 'delete' : previous;
      row['payload'] = jsonEncode(contact.toJson());
      return;
    }
    queue.add({'id': ++_id, 'contactId': contact.id, 'action': action, 'payload': jsonEncode(contact.toJson()), 'attempts': 0, 'nextRetryAt': null});
  }
}

void main() {
  setUpAll(() {
    registerFallbackValue(const Contact(id: 'fallback', firstName: 'Fallback', lastName: 'Contact'));
    registerFallbackValue(Uri.parse('https://example.com'));
  });

  const contact = Contact(id: 'local-1', firstName: 'Offline', lastName: 'Contact', email: 'offline@example.com');
  late QueueLocal local;
  late MockRemote remote;
  late MockConnectivity connectivity;
  late PersistentSyncQueue queue;

  setUp(() {
    local = QueueLocal();
    remote = MockRemote();
    connectivity = MockConnectivity();
    when(() => connectivity.isOnline).thenAnswer((_) async => true);
    when(() => remote.create(any())).thenAnswer((_) async => null);
    when(() => remote.update(any())).thenAnswer((_) async {});
    when(() => remote.delete(any())).thenAnswer((_) async {});
    queue = PersistentSyncQueue(local, remote, connectivity, now: () => DateTime(2026, 1, 1));
  });

  test('offline create/edit/delete operations compact correctly', () async {
    await local.enqueue('create', contact);
    await local.enqueue('update', contact.copyWith(firstName: 'Edited'));
    expect((await local.pendingOperations()).single['action'], 'create');
    expect(Contact.fromJson(jsonDecode((await local.pendingOperations()).single['payload']! as String) as Map<String, dynamic>).firstName, 'Edited');

    await local.enqueue('delete', contact);
    expect(await local.pendingOperations(), isEmpty);

    await local.enqueue('update', contact);
    await local.enqueue('delete', contact);
    expect((await local.pendingOperations()).single['action'], 'delete');
  });

  test('flushes on connectivity and maps a temporary ID', () async {
    local.contacts[contact.id] = contact.copyWith(syncStatus: ContactSyncStatus.pending);
    await local.enqueue('create', contact);
    when(() => remote.create(any())).thenAnswer((_) async => contact.copyWith(id: 'api_99'));
    await queue.flush();
    verify(() => remote.create(any())).called(1);
    expect(local.contacts.containsKey('api_99'), isTrue);
    expect(await local.pendingOperations(), isEmpty);
  });

  test('failure persists exponential nextRetryAt and max attempts marks failed', () async {
    local.contacts[contact.id] = contact.copyWith(syncStatus: ContactSyncStatus.pending);
    await local.enqueue('update', contact);
    when(() => remote.update(any())).thenThrow(TimeoutException('timed out'));
    await queue.flush();
    final first = (await local.pendingOperations()).single;
    expect(first['attempts'], 1);
    expect(first['nextRetryAt'], DateTime(2026, 1, 1).add(const Duration(milliseconds: 600)).millisecondsSinceEpoch);

    local.queue.single['nextRetryAt'] = null;
    for (var i = 0; i < 4; i++) {
      await queue.flush();
      local.queue.single['nextRetryAt'] = null;
    }
    expect(local.contacts[contact.id]!.syncStatus, ContactSyncStatus.failed);
  });

  test('server failure leaves local data and queue pending', () async {
    local.contacts[contact.id] = contact.copyWith(syncStatus: ContactSyncStatus.pending);
    await local.enqueue('update', contact);
    when(() => remote.update(any())).thenThrow(StateError('500'));
    await queue.flush();
    expect(local.contacts[contact.id]!.email, contact.email);
    expect(await local.pendingOperations(), isNotEmpty);
  });

  test('emits exactly one failure outcome per attempt', () async {
    local.contacts[contact.id] = contact.copyWith(syncStatus: ContactSyncStatus.pending);
    await local.enqueue('update', contact);
    when(() => remote.update(any())).thenThrow(StateError('500'));
    final events = <SyncQueueEvent>[];
    final subscription = queue.events.listen(events.add);
    await queue.flush();
    await Future<void>.delayed(Duration.zero);
    expect(events, hasLength(1));
    expect(events.single.status, ContactSyncStatus.pending);
    await subscription.cancel();
  });

  test('connection drop leaves the operation queued', () async {
    local.contacts[contact.id] = contact;
    await local.enqueue('update', contact);
    when(() => remote.update(any())).thenAnswer((_) async {
      when(() => connectivity.isOnline).thenAnswer((_) async => false);
      throw const SocketException('dropped');
    });
    await queue.flush();
    expect(await local.pendingOperations(), isNotEmpty);
    expect(local.contacts[contact.id], isNotNull);
  });

  test('404 update for a locally-created contact marks it synced', () async {
    final client = MockHttpClient();
    when(() => client.put(any(), headers: any(named: 'headers'), body: any(named: 'body'))).thenAnswer((_) async => http.Response('', 404));
    final realRemote = DummyJsonContactRemoteDataSource(client: client);
    final created = contact.copyWith(id: 'api_99', createdLocally: true, syncStatus: ContactSyncStatus.pending);
    local.contacts[created.id] = created;
    await local.enqueue('update', created);
    final realQueue = PersistentSyncQueue(local, realRemote, connectivity);
    await realQueue.flush();
    expect(local.contacts[created.id]!.syncStatus, ContactSyncStatus.synced);
    expect(await local.pendingOperations(), isEmpty);
  });
}
