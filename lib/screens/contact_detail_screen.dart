import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../models/contact.dart';
import '../state/contacts_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/contact_avatar.dart';
import '../widgets/info_row.dart';
import '../widgets/quick_action_button.dart';
import '../widgets/status_badge.dart';

/// Displays a single contact's full profile, quick actions, grouped details, and delete action.
class ContactDetailScreen extends StatelessWidget {
  const ContactDetailScreen({
    super.key,
    required this.controller,
    required this.contactId,
  });

  final ContactsController controller;
  final String contactId;

  Future<void> _openEdit(BuildContext context, Contact contact) async {
    await context.push<Contact>('/contacts/${contact.id}/edit', extra: contact);
  }

  Future<void> _confirmDelete(BuildContext context, Contact contact) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Contact'),
        content: Text('Are you sure you want to delete ${contact.fullName}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.errorText),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await controller.deleteContact(contact.id);
        if (context.mounted) context.pop();
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not delete contact: $error')),
          );
        }
      }
    }
  }

  void _showActionFeedback(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final contact = controller.findById(contactId);
        if (contact == null) {
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(child: Text('Contact not found')),
          );
        }

        final hasPhone = contact.phone.trim().isNotEmpty;
        final hasEmail = contact.email.trim().isNotEmpty;

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            leadingWidth: 110,
            leading: TextButton.icon(
              onPressed: () => context.pop(),
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: AppColors.primaryLink,
              ),
              label: const Text(
                'Contacts',
                style: TextStyle(
                  color: AppColors.primaryLink,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => _openEdit(context, contact),
                child: const Text(
                  'Edit',
                  style: TextStyle(
                    color: AppColors.primaryLink,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Center(
                child: ContactAvatar(
                  photoUrl: contact.photoUrl,
                  initials: contact.initials,
                  seedText: contact.fullName,
                  size: 96,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                contact.fullName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (contact.subtitleSummary.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  contact.subtitleSummary,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13.5,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Center(child: SyncStatusDot(status: contact.syncStatus)),
              if (contact.syncStatus == ContactSyncStatus.failed)
                Center(
                  child: TextButton.icon(
                    onPressed: () =>
                        controller.retrySync(retryFailed: true),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Retry sync'),
                  ),
                ),
              const SizedBox(height: 20),
              Row(
                children: [
                  QuickActionButton(
                    icon: Icons.phone_outlined,
                    label: 'Call',
                    enabled: hasPhone,
                    onTap: () => _showActionFeedback(
                      context,
                      'Calling ${contact.phone}',
                    ),
                  ),
                  const SizedBox(width: 12),
                  QuickActionButton(
                    icon: Icons.chat_bubble_outline_rounded,
                    label: 'Message',
                    enabled: hasPhone,
                    onTap: () => _showActionFeedback(
                      context,
                      'Messaging ${contact.phone}',
                    ),
                  ),
                  const SizedBox(width: 12),
                  QuickActionButton(
                    icon: Icons.mail_outline_rounded,
                    label: 'Email',
                    enabled: hasEmail,
                    onTap: () => _showActionFeedback(
                      context,
                      'Emailing ${contact.email}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              GroupedCard(
                children: [
                  InfoRow(
                    label: 'Mobile',
                    value: contact.phone,
                    isActionLink: true,
                    onTap: () => _showActionFeedback(
                      context,
                      'Calling ${contact.phone}',
                    ),
                  ),
                  InfoRow(
                    label: 'Work Email',
                    value: contact.email,
                    isActionLink: true,
                    onTap: () => _showActionFeedback(
                      context,
                      'Emailing ${contact.email}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              GroupedCard(
                children: [
                  InfoRow(label: 'Company', value: contact.company),
                  InfoRow(label: 'Address', value: contact.address),
                ],
              ),
              const SizedBox(height: 16),
              AppCard(
                onTap: () => _confirmDelete(context, contact),
                padding: const EdgeInsets.symmetric(vertical: 15),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.delete_outline_rounded,
                      size: 19,
                      color: AppColors.errorText,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Delete Contact',
                      style: TextStyle(
                        color: AppColors.errorText,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
