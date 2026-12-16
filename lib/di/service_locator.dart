import '../state/contacts_controller.dart';

final class ServiceLocator {
  ServiceLocator._();
  static final ServiceLocator instance = ServiceLocator._();
  ContactsController createContactsController() => ContactsController();
}
