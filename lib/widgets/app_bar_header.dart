import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../core/constants/app_colors.dart';
import '../providers/sensor_simulation_provider.dart';
import 'esp32_wifi_sheet.dart';
import 'settings_bottom_sheet.dart';

/// Floating capsule top header shared across all primary monitoring screens.
class AppBarHeader extends StatelessWidget implements PreferredSizeWidget {
  static const double capsuleHeight = 58.0;
  static const double verticalMargin = 8.0;
  static const double totalHeight = capsuleHeight + (verticalMargin * 2);

  final String title;
  final String subtitle;
  final IconData leadingIcon;
  final Color leadingColor;

  const AppBarHeader({
    super.key,
    this.title = 'AquaMonitor',
    this.subtitle = 'Water Treatment System',
    this.leadingIcon = Icons.water_drop_rounded,
    this.leadingColor = AppColors.navyBlue,
  });

  /// Total preferred height including top and bottom floating margins.
  @override
  Size get preferredSize => const Size.fromHeight(totalHeight);

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16.0,
        topPadding + verticalMargin,
        16.0,
        verticalMargin,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(capsuleHeight / 2),
          boxShadow: [
            BoxShadow(
              color: AppColors.navyBlue.withValues(alpha: 0.08),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Material(
          color: Colors.white.withValues(alpha: 0.96),
          shape: StadiumBorder(
            side: BorderSide(
              color: AppColors.borderLight.withValues(alpha: 0.9),
              width: 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            height: capsuleHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10.0),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: leadingColor,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      leadingIcon,
                      color: Colors.white,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.navyBlue,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Wi-Fi & Koneksi ESP32',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (ctx) => const Esp32WifiSheet(),
                        );
                      },
                      child: Builder(
                        builder: (context) {
                          final isEspOnline = context
                              .select<SensorSimulationProvider, bool>(
                                (p) => p.isEsp32Online,
                              );
                          final hasError = context
                              .select<SensorSimulationProvider, bool>(
                                (p) => p.firebaseError != null,
                              );
                          final bgColor = isEspOnline
                              ? AppColors.statusNormalBg
                              : hasError
                                  ? AppColors.statusCriticalBg
                                  : AppColors.lightTechBlue;
                          final borderColor = isEspOnline
                              ? AppColors.statusNormalBorder
                              : hasError
                                  ? AppColors.statusCriticalBorder
                                  : AppColors.techBlue.withValues(alpha: 0.14);
                          final iconColor = isEspOnline
                              ? AppColors.statusNormal
                              : hasError
                                  ? AppColors.statusCritical
                                  : AppColors.navyBlue;
                          return Ink(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: bgColor,
                              shape: BoxShape.circle,
                              border: Border.all(color: borderColor),
                            ),
                            child: Icon(
                              hasError && !isEspOnline
                                  ? Icons.wifi_off_rounded
                                  : Icons.wifi_rounded,
                              color: iconColor,
                              size: 19,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: 'Pengaturan Simulasi',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (ctx) => const SettingsBottomSheet(),
                        );
                      },
                      child: Ink(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: AppColors.lightTechBlue,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.techBlue.withValues(alpha: 0.14),
                          ),
                        ),
                        child: const Icon(
                          Icons.tune_rounded,
                          color: AppColors.navyBlue,
                          size: 19,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
