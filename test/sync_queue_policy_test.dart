import 'package:flutter_test/flutter_test.dart';
import 'package:contacts_manager/domain/sync_queue_policy.dart';
import 'package:contacts_manager/models/contact.dart';

void main() {
  const policy = SyncQueuePolicy();
  const contact = Contact(
    id: 'local-1',
    firstName: 'Offline',
    lastName: 'Contact',
  );

  test('preserves edit then delete ordering', () {
    final ordered = policy.order([
      const QueuedContactOperation(
        action: 'delete',
        contact: contact,
        sequence: 2,
      ),
      const QueuedContactOperation(
        action: 'update',
        contact: contact,
        sequence: 1,
      ),
    ]);
    expect(ordered.map((operation) => operation.action), ['update', 'delete']);
  });

  test('uses exponential retry delays with a cap', () {
    expect(policy.retryDelay(0), const Duration(milliseconds: 300));
    expect(policy.retryDelay(1), const Duration(milliseconds: 600));
    expect(policy.retryDelay(4), const Duration(milliseconds: 4800));
    expect(policy.retryDelay(9), const Duration(milliseconds: 4800));
  });
}
