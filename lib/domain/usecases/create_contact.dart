import '../../models/contact.dart';
import '../contact_repository.dart';

final class CreateContact {
  const CreateContact(this.repository);
  final ContactRepository repository;
  Future<Contact> call(Contact contact) async {
    final localContact = contact.copyWith(
      createdLocally: true,
      syncStatus: ContactSyncStatus.pending,
    );
    await repository.saveAndEnqueue('create', localContact);
    return localContact;
  }
}
