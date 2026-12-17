import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../models/contact.dart';
import '../state/contacts_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/contact_list_tile.dart';
import '../widgets/empty_state_card.dart';
import '../widgets/status_badge.dart';
import '../widgets/status_banner.dart';

/// Main Contacts screen supporting populated grouped list, search, offline banner,
/// API error banner, and empty state — with zero hardcoded mock contacts.
class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key, required this.controller});

  final ContactsController controller;

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.controller.searchQuery,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openAddContact() async {
    final created = await context.push<Contact>('/contacts/new');
    if (created != null) {
      widget.controller.addContact(created);
    }
  }

  void _openContactDetail(Contact contact) {
    context.push('/contacts/${contact.id}');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final grouped = ctrl.groupedContacts;
        final isEmpty = ctrl.totalCount == 0;
        final hasNoSearchMatches = !isEmpty && grouped.isEmpty;

        return Scaffold(
          backgroundColor: AppColors.background,
          floatingActionButton: isEmpty
              ? null
              : FloatingActionButton(
                  onPressed: _openAddContact,
                  backgroundColor: AppColors.primaryBright,
                  foregroundColor: Colors.white,
                  shape: const CircleBorder(),
                  elevation: 4,
                  child: const Icon(Icons.add_rounded, size: 28),
                ),
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _HeaderSection(
                  totalCount: ctrl.totalCount,
                  isOffline: ctrl.isOffline,
                  sortOption: ctrl.sortOption,
                  onSortChanged: ctrl.setSortOption,
                  onToggleOffline: () {
                    ctrl.setConnectivity(
                      ctrl.isOffline
                          ? ConnectivityStatus.online
                          : ConnectivityStatus.offline,
                    );
                  },
                ),
                if (!isEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: SearchFieldBar(
                      controller: _searchController,
                      onChanged: ctrl.setSearchQuery,
                      onClear: () {
                        _searchController.clear();
                        ctrl.setSearchQuery('');
                      },
                    ),
                  ),
                ],
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: ctrl.refresh,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (notification.metrics.extentAfter < 320) {
                          ctrl.loadNextPage();
                        }
                        return false;
                      },
                      child: _buildBody(
                        ctrl: ctrl,
                        grouped: grouped,
                        isEmpty: isEmpty,
                        hasNoSearchMatches: hasNoSearchMatches,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody({
    required ContactsController ctrl,
    required Map<String, List<Contact>> grouped,
    required bool isEmpty,
    required bool hasNoSearchMatches,
  }) {
    if (isEmpty && ctrl.apiErrorMessage == null && !ctrl.isOffline) {
      if (ctrl.isInitializing) {
        return const Center(
          child: CircularProgressIndicator(color: AppColors.primaryBright),
        );
      }
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            child: EmptyStateCard(
              title: 'No Contacts Yet',
              subtitle:
                  'Your address book is empty. Add your first contact to keep phone numbers, emails, and addresses organized.',
              icon: Icons.person_outline_rounded,
              actionLabel: 'Add Contact',
              actionIcon: Icons.person_add_alt_1_rounded,
              onAction: _openAddContact,
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      children: [
        if (ctrl.isOffline) ...[
          StatusBanner.offline(
            trailing: TextButton(
              onPressed: ctrl.refresh,
              child: const Text('Retry'),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (ctrl.apiErrorMessage != null) ...[
          StatusBanner.error(
            title: 'Unable to sync contacts',
            subtitle: ctrl.apiErrorMessage!,
            trailing: TextButton(
              onPressed: ctrl.retryNextPage,
              child: const Text('Retry'),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (ctrl.failedCount > 0) ...[
          StatusBanner.error(
            title: '${ctrl.failedCount} changes failed to sync',
            subtitle: 'Your local changes are safe. Retry synchronization.',
            trailing: TextButton(
              onPressed: ctrl.retrySync,
              child: const Text('Retry'),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: EmptyStateCard(
              title: 'No Contacts Yet',
              subtitle:
                  'Your address book is empty. Add your first contact to keep phone numbers, emails, and addresses organized.',
              icon: Icons.person_outline_rounded,
              actionLabel: 'Add Contact',
              actionIcon: Icons.person_add_alt_1_rounded,
              onAction: _openAddContact,
            ),
          )
        else if (hasNoSearchMatches)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: EmptyStateCard(
              title: 'No results for “${ctrl.searchQuery.trim()}”',
              subtitle:
                  'Try searching by a different name, email address, or phone number.',
              icon: Icons.search_off_rounded,
              actionLabel: 'Clear Search',
              onAction: () {
                _searchController.clear();
                ctrl.setSearchQuery('');
              },
            ),
          )
        else
          for (final entry in grouped.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
              child: Text(
                entry.key,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            GroupedCard(
              dividerIndent: 76,
              margin: const EdgeInsets.only(bottom: 10),
              children: [
                for (final contact in entry.value)
                  ContactListTile(
                    contact: contact,
                    onTap: () => _openContactDetail(contact),
                  ),
              ],
            ),
          ],
        if (ctrl.isLoadingPage)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }
}

class _HeaderSection extends StatelessWidget {
  const _HeaderSection({
    required this.totalCount,
    required this.isOffline,
    required this.onToggleOffline,
    required this.sortOption,
    required this.onSortChanged,
  });

  final int totalCount;
  final bool isOffline;
  final VoidCallback onToggleOffline;
  final ContactSortOption sortOption;
  final ValueChanged<ContactSortOption> onSortChanged;

  @override
  Widget build(BuildContext context) {
    final countLabel = totalCount == 1 ? '1 Contact' : '$totalCount Contacts';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Contacts',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  countLabel,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (isOffline)
            GestureDetector(
              onTap: onToggleOffline,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: StatusPill.offline(),
              ),
            ),
          PopupMenuButton<ContactSortOption>(
            tooltip: 'Sort contacts',
            initialValue: sortOption,
            onSelected: onSortChanged,
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: ContactSortOption.name,
                child: Text('Sort by name'),
              ),
              PopupMenuItem(
                value: ContactSortOption.email,
                child: Text('Sort by email'),
              ),
            ],
            icon: const Icon(Icons.sort_rounded, color: AppColors.primaryLink),
          ),
        ],
      ),
    );
  }
}
