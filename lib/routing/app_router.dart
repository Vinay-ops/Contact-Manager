import 'package:go_router/go_router.dart';

import '../screens/home_shell.dart';
import '../screens/splash_screen.dart';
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
    ],
  );
}
