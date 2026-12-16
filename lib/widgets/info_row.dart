import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Reusable label + value row used inside GroupedCard on the Contact Detail screen.
class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.label,
    required this.value,
    this.isActionLink = false,
    this.onTap,
  });

  final String label;
  final String value;
  final bool isActionLink;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final displayValue = value.trim().isEmpty ? '—' : value.trim();

    Widget content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            displayValue,
            style: TextStyle(
              color: (isActionLink && value.trim().isNotEmpty)
                  ? AppColors.primaryLink
                  : AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w400,
              height: 1.35,
            ),
          ),
        ],
      ),
    );

    if (onTap != null && value.trim().isNotEmpty) {
      content = InkWell(onTap: onTap, child: content);
    }

    return content;
  }
}
