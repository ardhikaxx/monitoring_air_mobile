import 'package:material_ui/material_ui.dart';
import '../core/constants/app_colors.dart';
import '../services/firebase_iot_service.dart';

/// Dashboard card for toggling the UV disinfection lamp ON or OFF.
class UvLampControlCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isOn;
  final bool? actualHardwareState;
  final bool isEspOnline;
  final ActuatorSyncState? syncState;
  final Color accentColor;
  final ValueChanged<bool> onChanged;

  const UvLampControlCard({
    super.key,
    this.title = 'Lampu UV',
    this.subtitle = 'MOSFET GPIO18 • Jangan tatap langsung sinar UV',
    required this.isOn,
    this.actualHardwareState,
    this.isEspOnline = false,
    this.syncState,
    this.accentColor = AppColors.uvPurple,
    required this.onChanged,
  });

  ActuatorSyncState get _effectiveSyncState {
    if (syncState != null) return syncState!;
    if (isEspOnline &&
        actualHardwareState != null &&
        actualHardwareState != isOn) {
      return ActuatorSyncState.waitingEsp32;
    }
    return ActuatorSyncState.synced;
  }

  @override
  Widget build(BuildContext context) {
    final activeIconColor = isOn ? accentColor : AppColors.textMuted;
    final state = _effectiveSyncState;

    final (Color dotColor, Color textColor, String label) = switch (state) {
      ActuatorSyncState.waitingFirebase => (
          AppColors.statusWarning,
          AppColors.statusWarning,
          'Mengirim ke Firebase...',
        ),
      ActuatorSyncState.waitingEsp32 => (
          AppColors.statusWarning,
          AppColors.statusWarning,
          'Menunggu ESP32...',
        ),
      ActuatorSyncState.espTimeout => (
          AppColors.statusCritical,
          AppColors.statusCritical,
          'ESP32 belum merespons',
        ),
      ActuatorSyncState.failSafe => (
          AppColors.statusCritical,
          AppColors.statusCritical,
          'Fail-safe aktif (OFF)',
        ),
      ActuatorSyncState.espOffline => (
          AppColors.statusOffline,
          AppColors.textMuted,
          'ESP32 offline • ${isOn ? 'ON' : 'OFF'}',
        ),
      ActuatorSyncState.synced => (
          isOn ? AppColors.statusNormal : AppColors.statusOffline,
          isOn ? AppColors.statusNormal : AppColors.textMuted,
          isOn ? 'Aktif • ON' : 'Mati • OFF',
        ),
    };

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
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isOn
                  ? accentColor.withValues(alpha: 0.1)
                  : AppColors.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isOn
                    ? accentColor.withValues(alpha: 0.25)
                    : AppColors.borderLight,
              ),
            ),
            child: Icon(
              Icons.flare_rounded,
              color: activeIconColor,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                const SizedBox(height: 5),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dotColor,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: isOn ? 'Matikan Lampu UV' : 'Hidupkan Lampu UV',
            child: SizedBox(
              height: 28,
              child: Transform.scale(
                scale: 0.85,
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
          ),
        ],
      ),
    );
  }
}
