import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'contacts_controller.dart';

final contactsControllerProvider = ChangeNotifierProvider<ContactsController>(
  (ref) => ContactsController(),
);
