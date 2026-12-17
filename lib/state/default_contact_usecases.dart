import '../data/contact_data_sources.dart';
import '../data/contact_repository_impl.dart';
import '../data/sync_queue.dart';
import '../domain/usecases/create_contact.dart';
import '../domain/usecases/delete_contact.dart';
import '../domain/usecases/get_contact.dart';
import '../domain/usecases/load_contacts_page.dart';
import '../domain/usecases/refresh_contacts.dart';
import '../domain/usecases/search_contacts.dart';
import '../domain/usecases/sync_pending.dart';
import '../domain/usecases/update_contact.dart';

final class ContactUseCases {
  ContactUseCases({required this.loadContactsPage, required this.refreshContacts, required this.searchContacts, required this.getContact, required this.createContact, required this.updateContact, required this.deleteContact, required this.syncPending});
  final LoadContactsPage loadContactsPage;
  final RefreshContacts refreshContacts;
  final SearchContacts searchContacts;
  final GetContact getContact;
  final CreateContact createContact;
  final UpdateContact updateContact;
  final DeleteContact deleteContact;
  final SyncPending syncPending;
}

ContactUseCases createDefaultContactUseCases() {
  final local = SqliteContactLocalDataSource();
  final remote = DummyJsonContactRemoteDataSource();
  final connectivity = DeviceConnectivityService();
  final repository = ContactRepositoryImpl(local: local, remote: remote, connectivity: connectivity, syncQueue: PersistentSyncQueue(local, remote, connectivity));
  return ContactUseCases(loadContactsPage: LoadContactsPage(repository), refreshContacts: RefreshContacts(repository), searchContacts: SearchContacts(repository), getContact: GetContact(repository), createContact: CreateContact(repository), updateContact: UpdateContact(repository), deleteContact: DeleteContact(repository), syncPending: SyncPending(repository));
}
