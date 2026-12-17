import 'package:go_router/go_router.dart';

import '../screens/home_shell.dart';
import '../screens/splash_screen.dart';
import '../screens/contact_detail_screen.dart';
import '../screens/contact_form_screen.dart';
import '../models/contact.dart';
import '../state/contacts_controller.dart';

GoRouter createAppRouter(ContactsController controller) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) =>
            SplashScreen(onFinished: () => context.go('/contacts')),
      ),
      GoRoute(
        path: '/contacts',
        builder: (context, state) => HomeShell(controller: controller),
      ),
      GoRoute(
        path: '/contacts/new',
        builder: (context, state) =>
            ContactFormScreen(onSave: controller.addContact),
      ),
      GoRoute(
        path: '/contacts/:id',
        builder: (context, state) => ContactDetailScreen(
          controller: controller,
          contactId: state.pathParameters['id']!,
        ),
        routes: [
          GoRoute(
            path: 'edit',
            builder: (context, state) => ContactFormScreen(
              existingContact: state.extra as Contact?,
              onSave: controller.updateContact,
            ),
          ),
        ],
      ),
    ],
  );
}
