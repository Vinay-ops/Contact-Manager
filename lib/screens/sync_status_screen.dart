import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/contact.dart';
import '../state/contacts_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/metric_card.dart';
import '../widgets/primary_button.dart';
import '../widgets/status_badge.dart';
import '../widgets/status_banner.dart';
import '../state/providers.dart';

/// Displays cloud synchronization state, pending/failed counters, retry action,
/// and recent/pending changes without mock data.
class SyncStatusScreen extends StatelessWidget {
  const SyncStatusScreen({super.key, required this.controller});

  final ContactsController controller;

  String _formatLastSynced(DateTime? dt) {
    if (dt == null) return 'Last synced: Never';
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return 'Last synced: Today, $hour:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final ctrl = controller;
        final isOffline = ctrl.isOffline;

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
              children: [
                const Text(
                  'Sync Status',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Cloud synchronization and pending device changes',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13.5,
                  ),
                ),
                Consumer(
                  builder: (context, ref, _) {
                    final theme = ref.watch(themeControllerProvider);
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        const Text('Dark theme'),
                        Switch(
                          value: theme.mode == ThemeMode.dark,
                          onChanged: theme.setDarkMode,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
                AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: isOffline
                              ? AppColors.warningBg
                              : AppColors.successBg,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isOffline
                              ? Icons.cloud_off_outlined
                              : Icons.cloud_done_outlined,
                          color: isOffline
                              ? AppColors.warningAccent
                              : AppColors.successText,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  isOffline ? 'Offline' : 'Online',
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                isOffline
                                    ? StatusPill.offline()
                                    : StatusPill.connected(),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _formatLastSynced(ctrl.lastSyncedAt),
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    MetricCard(
                      label: 'Pending',
                      count: ctrl.pendingCount,
                      icon: Icons.access_time_rounded,
                      accentColor: AppColors.warningAccent,
                    ),
                    const SizedBox(width: 12),
                    MetricCard(
                      label: 'Failed',
                      count: ctrl.failedCount,
                      icon: Icons.error_outline_rounded,
                      accentColor: AppColors.errorText,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (ctrl.failedCount > 0) ...[
                  StatusBanner.error(
                    title: 'Some changes need another attempt',
                    subtitle:
                        'Your local changes are safe. Retry sync when you have a connection.',
                  ),
                  const SizedBox(height: 14),
                ],
                PrimaryButton(
                  label: 'Retry Sync',
                  icon: Icons.sync_rounded,
                  isLoading: ctrl.isSyncing,
                  onPressed: isOffline
                      ? null
                      : () => ctrl.retrySync(retryFailed: true),
                ),
                const SizedBox(height: 22),
                const Text(
                  'Recent & Pending Changes',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 10),
                if (ctrl.syncLogs.isEmpty)
                  const AppCard(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                    child: Center(
                      child: Text(
                        'No recent or pending sync changes.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  )
                else
                  GroupedCard(
                    children: [
                      for (final entry in ctrl.syncLogs)
                        _SyncLogRow(entry: entry),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SyncLogRow extends StatelessWidget {
  const _SyncLogRow({required this.entry});

  final SyncLogEntry entry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.contactName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  entry.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          StatusPill.fromSyncStatus(entry.status),
        ],
      ),
    );
  }
}
