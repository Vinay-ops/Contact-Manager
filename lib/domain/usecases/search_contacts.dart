import '../../models/contact.dart';
import '../contact_repository.dart';

final class SearchContacts {
  const SearchContacts(this.repository);
  final ContactRepository repository;
  Future<List<Contact>> call(String query) async {
    final contacts = await repository.loadLocal();
    final value = query.trim().toLowerCase();
    if (value.isEmpty) return contacts;
    return contacts.where((contact) => contact.fullName.toLowerCase().contains(value) || contact.email.toLowerCase().contains(value) || contact.phone.toLowerCase().contains(value)).toList();
  }
}
