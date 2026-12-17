import '../../models/contact.dart';
import '../contact_repository.dart';

final class RefreshContacts {
  const RefreshContacts(this.repository);
  final ContactRepository repository;
  Future<List<Contact>> call({int limit = 20}) => repository.fetchPage(skip: 0, limit: limit);
}
