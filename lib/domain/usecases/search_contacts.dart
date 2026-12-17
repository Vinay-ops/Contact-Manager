import '../../models/contact.dart';
import '../contact_repository.dart';

final class SearchContacts {
  const SearchContacts(this.repository);
  final ContactRepository repository;
  Future<List<Contact>> call(String query) async {
    final value = query.trim().toLowerCase();
    if (value.isEmpty) return repository.loadLocal();
    if (await repository.isOnline) return repository.search(value);
    final contacts = await repository.loadLocal();
    return contacts.where((contact) => contact.fullName.toLowerCase().contains(value) || contact.email.toLowerCase().contains(value) || contact.phone.toLowerCase().contains(value)).toList();
  }
}
