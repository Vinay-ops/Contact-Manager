import '../../models/contact.dart';
import '../contact_repository.dart';

final class UpdateContact {
  const UpdateContact(this.repository);
  final ContactRepository repository;
  Future<void> call(Contact contact) async { await repository.save(contact); await repository.enqueue('update', contact); }
}
