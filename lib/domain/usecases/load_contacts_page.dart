import '../../models/contact.dart';
import '../contact_repository.dart';

final class LoadContactsPage {
  const LoadContactsPage(this.repository);
  final ContactRepository repository;
  Future<List<Contact>> call({required int skip, int limit = 20}) => repository.fetchPage(skip: skip, limit: limit);
}
