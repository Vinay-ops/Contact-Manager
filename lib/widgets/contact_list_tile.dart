import 'package:flutter/material.dart';
import '../models/contact.dart';
import '../theme/app_theme.dart';
import 'contact_avatar.dart';
import 'status_badge.dart';

/// Reusable contact row used inside alphabetical GroupedCard sections.
class ContactListTile extends StatelessWidget {
  const ContactListTile({super.key, required this.contact, this.onTap});

  final Contact contact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            ContactAvatar(
              photoUrl: contact.photoUrl,
              initials: contact.initials,
              seedText: contact.fullName,
              size: 46,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    contact.fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (contact.email.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      contact.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                  if (contact.phone.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      contact.phone,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            SyncStatusDot(status: contact.syncStatus),
          ],
        ),
      ),
    );
  }
}
