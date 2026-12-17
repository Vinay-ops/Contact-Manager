import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Reusable banner for offline notices or API/sync warnings.
class StatusBanner extends StatelessWidget {
  const StatusBanner({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.backgroundColor = AppColors.warningBannerBg,
    this.foregroundColor = AppColors.warningText,
    this.trailing,
  });

  factory StatusBanner.offline({Widget? trailing}) {
    return StatusBanner(
      icon: Icons.cloud_off_outlined,
      title: 'You are offline',
      subtitle: 'Changes will sync when back online.',
      trailing: trailing,
    );
  }

  factory StatusBanner.error({
    required String title,
    required String subtitle,
    Widget? trailing,
  }) {
    return StatusBanner(
      icon: Icons.error_outline_rounded,
      title: title,
      subtitle: subtitle,
      backgroundColor: AppColors.errorBg,
      foregroundColor: AppColors.errorText,
      trailing: trailing,
    );
  }

  final IconData icon;
  final String title;
  final String subtitle;
  final Color backgroundColor;
  final Color foregroundColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: foregroundColor, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: foregroundColor,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: foregroundColor.withValues(alpha: 0.9),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}
