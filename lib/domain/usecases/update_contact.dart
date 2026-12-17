import '../../models/contact.dart';
import '../contact_repository.dart';

final class UpdateContact {
  const UpdateContact(this.repository);
  final ContactRepository repository;
  Future<void> call(Contact contact) => repository.saveAndEnqueue(
    'update',
    contact.copyWith(syncStatus: ContactSyncStatus.pending),
  );
}
