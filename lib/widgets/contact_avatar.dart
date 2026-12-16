import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Reusable circular contact avatar supporting network/asset photo, initials, or empty placeholder,
/// plus an optional camera badge for photo selection in forms.
class ContactAvatar extends StatelessWidget {
  const ContactAvatar({
    super.key,
    this.photoUrl,
    this.initials = '',
    this.seedText = '',
    this.size = 44,
    this.showCameraBadge = false,
    this.onTap,
  });

  final String? photoUrl;
  final String initials;
  final String seedText;
  final double size;
  final bool showCameraBadge;
  final VoidCallback? onTap;

  static const _pastelPalettes = [
    (bg: Color(0xFFE0E7FF), fg: Color(0xFF1D4ED8)), // Blue
    (bg: Color(0xFFDCFCE7), fg: Color(0xFF15803D)), // Green
    (bg: Color(0xFFFEE2E2), fg: Color(0xFFB91C1C)), // Red/Pink
    (bg: Color(0xFFFEF3C7), fg: Color(0xFFB45309)), // Amber
    (bg: Color(0xFFF3E8FF), fg: Color(0xFF7E22CE)), // Purple
  ];

  @override
  Widget build(BuildContext context) {
    final hasPhoto = photoUrl != null && photoUrl!.trim().isNotEmpty;
    final hasInitials = initials.trim().isNotEmpty && initials.trim() != '?';

    final paletteIndex = seedText.isEmpty
        ? 0
        : seedText.codeUnits.fold<int>(0, (a, b) => a + b) %
              _pastelPalettes.length;
    final palette = _pastelPalettes[paletteIndex];

    Widget avatarCircle;
    if (hasPhoto) {
      avatarCircle = ClipOval(
        child: Image.network(
          photoUrl!,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _buildFallback(hasInitials, palette),
        ),
      );
    } else {
      avatarCircle = _buildFallback(hasInitials, palette);
    }

    if (!showCameraBadge) {
      return GestureDetector(onTap: onTap, child: avatarCircle);
    }

    final badgeSize = (size * 0.3).clamp(24.0, 32.0);
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            avatarCircle,
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: badgeSize,
                height: badgeSize,
                decoration: BoxDecoration(
                  color: AppColors.primaryBright,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
                child: Icon(
                  Icons.camera_alt_outlined,
                  size: badgeSize * 0.52,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFallback(bool hasInitials, ({Color bg, Color fg}) palette) {
    if (!hasInitials) {
      return Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          color: Color(0xFFE2E6EC),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.person_outline_rounded,
          size: size * 0.48,
          color: AppColors.textSecondary,
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: palette.bg, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          color: palette.fg,
          fontSize: size * 0.34,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
