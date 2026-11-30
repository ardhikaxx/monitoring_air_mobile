import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../core/constants/app_colors.dart';
import '../core/utils/date_formatter.dart';
import '../providers/sensor_simulation_provider.dart';
import '../widgets/app_bar_header.dart';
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
      appBar: const AppBarHeader(),
      body: RefreshIndicator(
        color: AppColors.techBlue,
        onRefresh: () async {
          await provider.refreshAllData();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Sleek Header Title
              _buildHeaderTitle(provider),

              const SizedBox(height: 14),

              // 2. Water Pump ON/OFF Control Cards
              Row(
                children: [
                  Expanded(
                    child: PumpControlCard(
                      title: 'Pompa Inlet',
                      subtitle: 'Pompa Air Baku',
                      isOn: provider.isInletPumpOn,
                      accentColor: AppColors.rawWater,
                      onChanged: provider.setInletPump,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PumpControlCard(
                      title: 'Pompa Outlet',
                      subtitle: 'Pompa Air Bersih',
                      isOn: provider.isOutletPumpOn,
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

              const SizedBox(height: 16),
              // Footer
              const Center(
                child: Text(
                  'AquaMonitor • IoT Water Treatment System',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ),

              // Bottom padding for Floating Pill Bottom Nav
              const SizedBox(height: 85),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderTitle(SensorSimulationProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Dashboard Monitoring',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.navyBlue,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Pembaruan ${DateFormatter.formatShortTime(provider.device.lastSync)} WIB',
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.textMuted,
          ),
        ),
      ],
    );
  }
}
