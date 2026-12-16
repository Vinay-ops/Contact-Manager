import 'package:flutter/material.dart';
import '../models/contact.dart';
import '../theme/app_theme.dart';

/// Small colored pill badge used for Offline, Connected, Failed, Pending, Syncing, Synced.
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.icon,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
  });

  factory StatusPill.fromSyncStatus(ContactSyncStatus status) {
    switch (status) {
      case ContactSyncStatus.failed:
        return const StatusPill(
          label: 'Failed',
          backgroundColor: AppColors.errorBg,
          foregroundColor: AppColors.errorText,
          icon: Icons.error_outline_rounded,
        );
      case ContactSyncStatus.pending:
        return const StatusPill(
          label: 'Pending',
          backgroundColor: AppColors.warningBg,
          foregroundColor: AppColors.warningAccent,
          icon: Icons.access_time_rounded,
        );
      case ContactSyncStatus.syncing:
        return const StatusPill(
          label: 'Syncing',
          backgroundColor: AppColors.infoBg,
          foregroundColor: AppColors.infoText,
          icon: Icons.sync_rounded,
        );
      case ContactSyncStatus.synced:
        return const StatusPill(
          label: 'Synced',
          backgroundColor: AppColors.successBg,
          foregroundColor: AppColors.successText,
          icon: Icons.check_circle_outline_rounded,
        );
    }
  }

  factory StatusPill.offline() {
    return const StatusPill(
      label: 'Offline',
      backgroundColor: AppColors.warningBg,
      foregroundColor: AppColors.warningText,
      icon: Icons.cloud_off_outlined,
    );
  }

  factory StatusPill.connected() {
    return const StatusPill(
      label: 'Connected',
      backgroundColor: AppColors.successBg,
      foregroundColor: AppColors.successText,
    );
  }

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData? icon;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foregroundColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: foregroundColor,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Small 8px status dot shown on the trailing edge of contact rows.
class SyncStatusDot extends StatelessWidget {
  const SyncStatusDot({super.key, required this.status});

  final ContactSyncStatus status;

  @override
  Widget build(BuildContext context) {
    final Color color;
    switch (status) {
      case ContactSyncStatus.synced:
        color = AppColors.successDot;
      case ContactSyncStatus.pending:
      case ContactSyncStatus.syncing:
        color = AppColors.warningAccent;
      case ContactSyncStatus.failed:
        color = AppColors.errorText;
    }

    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
