import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'state/contacts_controller.dart';
import 'theme/app_theme.dart';
import 'state/providers.dart';
import 'routing/app_router.dart';

void main() {
  runApp(const ProviderScope(child: ContactsManagerApp()));
}

class ContactsManagerApp extends ConsumerStatefulWidget {
  const ContactsManagerApp({super.key, this.autoRefresh = true});

  final bool autoRefresh;

  @override
  ConsumerState<ContactsManagerApp> createState() => _ContactsManagerAppState();
}

class _ContactsManagerAppState extends ConsumerState<ContactsManagerApp> {
  ContactsController get _controller {
    final controller = ref.read(contactsControllerProvider);
    return controller;
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Contacts Manager',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(themeControllerProvider).mode,
      routerConfig: createAppRouter(_controller),
    );
  }
}
