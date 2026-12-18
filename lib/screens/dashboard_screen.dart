import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../core/constants/app_colors.dart';
import '../core/utils/date_formatter.dart';
import '../providers/sensor_simulation_provider.dart';
import '../widgets/app_bar_header.dart';
import '../widgets/iot_filter_3d_viewer.dart';
import '../widgets/pump_control_card.dart';
import '../widgets/sensor_group_gauge_card.dart';
import '../widgets/uv_lamp_control_card.dart';

class DashboardScreen extends StatelessWidget {
  final ValueChanged<int>? onNavigateToTab;

  const DashboardScreen({
    super.key,
    this.onNavigateToTab,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SensorSimulationProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBarHeader(
        title: 'Dashboard Monitoring',
        subtitle:
            'Pembaruan ${DateFormatter.formatShortTime(provider.device.lastSync)} WIB',
      ),
      body: RefreshIndicator(
        color: AppColors.techBlue,
        onRefresh: () async {
          await provider.refreshAllData();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(16.0, 0.0, 16.0, 14.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Interactive 3D Filter Multimedia Viewer with Side Vertical HUD Pills
              _build3dHeroSection(provider),

              if (provider.firebaseError != null) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.statusCriticalBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.statusCriticalBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.cloud_off_rounded,
                        size: 16,
                        color: AppColors.statusCritical,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          provider.firebaseError!,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.statusCritical,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 4),

              // 3. Water Pump ON/OFF Control Cards
              Row(
                children: [
                  Expanded(
                    child: PumpControlCard(
                      title: 'Pompa Inlet',
                      subtitle: 'Pompa 1 • Relay GPIO25',
                      isOn: provider.isInletPumpOn,
                      actualHardwareState: provider.esp32DeviceState?.pump1Actual,
                      isEspOnline: provider.isEsp32Online,
                      accentColor: AppColors.rawWater,
                      onChanged: provider.setInletPump,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PumpControlCard(
                      title: 'Pompa Outlet',
                      subtitle: 'Pompa 2 • Relay GPIO26',
                      isOn: provider.isOutletPumpOn,
                      actualHardwareState: provider.esp32DeviceState?.pump2Actual,
                      isEspOnline: provider.isEsp32Online,
                      accentColor: AppColors.techBlue,
                      onChanged: provider.setOutletPump,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // 3. UV Lamp ON/OFF Control Card
              UvLampControlCard(
                isOn: provider.isUvLampOn,
                actualHardwareState: provider.esp32DeviceState?.uvActual,
                isEspOnline: provider.isEsp32Online,
                onChanged: provider.setUvLamp,
              ),

              const SizedBox(height: 10),

              // 4. Stacked Sensor Inlet & Outlet Horizontal Gauge Cards
              SensorGroupGaugeCard(
                title: 'Sensor Inlet',
                subtitle: '4 Sensor Air Baku',
                sensors: provider.inletSensors,
                icon: Icons.input_rounded,
                accentColor: AppColors.rawWater,
                onTap: () => onNavigateToTab?.call(1),
              ),

              const SizedBox(height: 10),

              SensorGroupGaugeCard(
                title: 'Sensor Outlet',
                subtitle: '3 Sensor Air Hasil',
                sensors: provider.outletSensors,
                icon: Icons.output_rounded,
                accentColor: AppColors.techBlue,
                onTap: () => onNavigateToTab?.call(2),
              ),

              // Bottom padding for Floating Pill Bottom Nav
              const SizedBox(height: 85),
            ],
          ),
        ),
      ),
    );
  }

  Widget _build3dHeroSection(SensorSimulationProvider provider) {
    final flowText =
        '${provider.waterQualityComparison.flowRate.toStringAsFixed(1)} L/m';
    final vol = provider.device.totalProcessedVolume;
    final volumeText = vol < 100
        ? '${vol.toStringAsFixed(1)} L'
        : '${vol.toStringAsFixed(0)} L';

    return Stack(
      alignment: Alignment.center,
      children: [
        const IotFilter3dViewer(),
        Positioned(
          left: 0,
          child: IgnorePointer(
            child: _VerticalHudPill(
              icon: Icons.speed_rounded,
              accentColor: AppColors.accentCyan,
              primaryText: flowText,
              secondaryText: 'Debit',
              primaryColor: AppColors.navyBlue,
            ),
          ),
        ),
        Positioned(
          right: 0,
          child: IgnorePointer(
            child: _VerticalHudPill(
              icon: Icons.water_drop_rounded,
              accentColor: AppColors.techBlue,
              primaryText: volumeText,
              secondaryText: 'Olahan',
              primaryColor: AppColors.navyBlue,
            ),
          ),
        ),
      ],
    );
  }
}

class _VerticalHudPill extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final Color primaryColor;
  final String primaryText;
  final String secondaryText;

  const _VerticalHudPill({
    required this.icon,
    required this.accentColor,
    required this.primaryColor,
    required this.primaryText,
    required this.secondaryText,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 14,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              primaryText,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: primaryColor,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              secondaryText,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
