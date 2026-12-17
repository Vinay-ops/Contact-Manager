import '../../models/contact.dart';
import '../contact_repository.dart';

final class CreateContact {
  const CreateContact(this.repository);
  final ContactRepository repository;
  Future<void> call(Contact contact) async { await repository.save(contact); await repository.enqueue('create', contact); }
}
