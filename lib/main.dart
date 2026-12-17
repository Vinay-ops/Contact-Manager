import 'package:flutter/material.dart';
import 'screens/home_shell.dart';
import 'screens/splash_screen.dart';
import 'state/contacts_controller.dart';
import 'theme/app_theme.dart';
import 'di/service_locator.dart';

void main() {
  runApp(const ContactsManagerApp());
}

class ContactsManagerApp extends StatefulWidget {
  const ContactsManagerApp({super.key});

  @override
  State<ContactsManagerApp> createState() => _ContactsManagerAppState();
}

class _ContactsManagerAppState extends State<ContactsManagerApp> {
  final ContactsController _controller = ServiceLocator.instance
      .createContactsController();
  bool _showSplash = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Contacts Manager',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: _showSplash
          ? SplashScreen(
              onFinished: () {
                if (!mounted) return;
                setState(() => _showSplash = false);
              },
            )
          : HomeShell(controller: _controller),
    );
  }
}
