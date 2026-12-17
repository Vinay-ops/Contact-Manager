import '../../models/contact.dart';
import '../contact_repository.dart';

final class SearchContacts {
  const SearchContacts(this.repository);
  final ContactRepository repository;
  Future<List<Contact>> call(String query) async {
    final value = query.trim().toLowerCase();
    if (value.isEmpty) return repository.loadLocal();
    return repository.search(value);
  }
}
