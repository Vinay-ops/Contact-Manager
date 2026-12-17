import '../models/contact.dart';

final class QueuedContactOperation {
  const QueuedContactOperation({
    required this.action,
    required this.contact,
    required this.sequence,
  });
  final String action;
  final Contact contact;
  final int sequence;
}

final class SyncQueuePolicy {
  const SyncQueuePolicy();

  List<QueuedContactOperation> order(List<QueuedContactOperation> operations) {
    final sorted = List<QueuedContactOperation>.from(operations)
      ..sort((a, b) => a.sequence.compareTo(b.sequence));
    return sorted;
  }

  Duration retryDelay(int attempts) =>
      Duration(milliseconds: 300 * (1 << (attempts.clamp(0, 4))));
}
