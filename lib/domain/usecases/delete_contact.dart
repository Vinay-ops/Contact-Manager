import '../../models/contact.dart';
import '../contact_repository.dart';

final class DeleteContact {
  const DeleteContact(this.repository);
  final ContactRepository repository;
  Future<void> call(String id) async {
    final contacts = await repository.loadLocal();
    Contact? contact;
    for (final item in contacts) {
      if (item.id == id) {
        contact = item;
        break;
      }
    }
    if (contact != null) await repository.enqueue('delete', contact);
    await repository.remove(id);
  }
}
