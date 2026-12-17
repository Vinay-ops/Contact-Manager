import '../../models/contact.dart';
import '../contact_repository.dart';

final class CreateContact {
  const CreateContact(this.repository);
  final ContactRepository repository;
  Future<Contact> call(Contact contact) async {
    final localContact = contact.copyWith(createdLocally: true);
    await repository.save(localContact);
    await repository.enqueue('create', localContact);
    return localContact;
  }
}
