import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import '../core/constants/app_colors.dart';

/// Compact dashboard card for toggling an individual water pump ON or OFF.
class PumpControlCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isOn;
  final Color accentColor;
  final IconData icon;
  final ValueChanged<bool> onChanged;

  const PumpControlCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.isOn,
    required this.accentColor,
    required this.onChanged,
    this.icon = LucideIcons.fan,
  });

  @override
  Widget build(BuildContext context) {
    final activeIconColor = isOn ? accentColor : AppColors.textMuted;
    final statusColor = isOn ? AppColors.statusNormal : AppColors.textMuted;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isOn
              ? accentColor.withValues(alpha: 0.35)
              : AppColors.borderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: isOn
                      ? accentColor.withValues(alpha: 0.1)
                      : AppColors.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isOn
                        ? accentColor.withValues(alpha: 0.25)
                        : AppColors.borderLight,
                  ),
                ),
                child: Icon(icon, color: activeIconColor, size: 16),
              ),
              SizedBox(
                height: 28,
                child: Transform.scale(
                  scale: 0.82,
                  alignment: Alignment.centerRight,
                  child: Switch(
                    value: isOn,
                    onChanged: onChanged,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    activeThumbColor: Colors.white,
                    activeTrackColor: AppColors.statusNormal,
                    inactiveThumbColor: Colors.white,
                    inactiveTrackColor: AppColors.statusOfflineBorder,
                    trackOutlineColor: WidgetStateProperty.all(
                      Colors.transparent,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppColors.navyBlue,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 1),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 10,
              color: AppColors.textMuted,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isOn
                      ? AppColors.statusNormal
                      : AppColors.statusOffline,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                isOn ? 'Aktif • ON' : 'Mati • OFF',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
