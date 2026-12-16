import 'package:flutter/material.dart';
import '../state/contacts_controller.dart';
import '../widgets/app_bottom_nav.dart';
import 'contacts_screen.dart';
import 'sync_status_screen.dart';

/// Root navigation shell managing the Contacts and Sync tabs.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});

  final ContactsController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          ContactsScreen(controller: widget.controller),
          SyncStatusScreen(controller: widget.controller),
        ],
      ),
      bottomNavigationBar: AppBottomNav(
        currentIndex: _tabIndex,
        onTap: (index) => setState(() => _tabIndex = index),
      ),
    );
  }
}
