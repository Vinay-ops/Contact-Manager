import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'contacts_controller.dart';
import '../theme/theme_controller.dart';
import '../data/contact_data_sources.dart';
import '../data/contact_repository_impl.dart';
import '../data/sync_queue.dart';
import '../domain/contact_repository.dart';
import '../domain/usecases/create_contact.dart';
import '../domain/usecases/delete_contact.dart';
import '../domain/usecases/get_contact.dart';
import '../domain/usecases/load_contacts_page.dart';
import '../domain/usecases/refresh_contacts.dart';
import '../domain/usecases/search_contacts.dart';
import '../domain/usecases/sync_pending.dart';
import '../domain/usecases/update_contact.dart';
import 'default_contact_usecases.dart';

final contactRepositoryProvider = Provider<ContactRepository>(
  (ref) {
    final local = SqliteContactLocalDataSource();
    final remote = DummyJsonContactRemoteDataSource();
    final connectivity = DeviceConnectivityService();
    return ContactRepositoryImpl(local: local, remote: remote, connectivity: connectivity, syncQueue: PersistentSyncQueue(local, remote, connectivity));
  },
);

final loadContactsPageProvider = Provider<LoadContactsPage>((ref) => LoadContactsPage(ref.watch(contactRepositoryProvider)));
final refreshContactsProvider = Provider<RefreshContacts>((ref) => RefreshContacts(ref.watch(contactRepositoryProvider)));
final searchContactsProvider = Provider<SearchContacts>((ref) => SearchContacts(ref.watch(contactRepositoryProvider)));
final getContactProvider = Provider<GetContact>((ref) => GetContact(ref.watch(contactRepositoryProvider)));
final createContactProvider = Provider<CreateContact>((ref) => CreateContact(ref.watch(contactRepositoryProvider)));
final updateContactProvider = Provider<UpdateContact>((ref) => UpdateContact(ref.watch(contactRepositoryProvider)));
final deleteContactProvider = Provider<DeleteContact>((ref) => DeleteContact(ref.watch(contactRepositoryProvider)));
final syncPendingProvider = Provider<SyncPending>((ref) => SyncPending(ref.watch(contactRepositoryProvider)));

final contactsControllerProvider = ChangeNotifierProvider<ContactsController>(
  (ref) => ContactsController(useCases: ContactUseCases(
    loadContactsPage: ref.watch(loadContactsPageProvider),
    refreshContacts: ref.watch(refreshContactsProvider),
    searchContacts: ref.watch(searchContactsProvider),
    getContact: ref.watch(getContactProvider),
    createContact: ref.watch(createContactProvider),
    updateContact: ref.watch(updateContactProvider),
    deleteContact: ref.watch(deleteContactProvider),
    syncPending: ref.watch(syncPendingProvider),
  )),
);

final themeControllerProvider = ChangeNotifierProvider<ThemeController>(
  (ref) => ThemeController(),
);
