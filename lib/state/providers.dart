import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'contacts_controller.dart';
import '../theme/theme_controller.dart';

final contactsControllerProvider = ChangeNotifierProvider<ContactsController>(
  (ref) => ContactsController(),
);

final themeControllerProvider = ChangeNotifierProvider<ThemeController>(
  (ref) => ThemeController(),
);
