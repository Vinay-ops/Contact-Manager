import '../../models/contact.dart';
import '../contact_repository.dart';

final class GetContact {
  const GetContact(this.repository);
  final ContactRepository repository;
  Future<Contact?> call(String id) async {
    for (final contact in await repository.loadLocal()) {
      if (contact.id == id) return contact;
    }
    return null;
  }
}
