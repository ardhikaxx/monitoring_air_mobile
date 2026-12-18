import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../core/constants/app_colors.dart';
import '../models/sensor_model.dart';
import '../models/sensor_reading_model.dart';
import '../providers/sensor_simulation_provider.dart';
import '../widgets/app_bar_header.dart';
import '../widgets/sensor_monitoring_card.dart';

class OutletMonitoringScreen extends StatelessWidget {
  const OutletMonitoringScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SensorSimulationProvider>();
    final outletSensors = provider.outletSensors;
    final quality = provider.waterQualityComparison;

    final turbInSensor = provider.getSensorById('SEN-IN-TURB');
    final phInSensor = provider.getSensorById('SEN-IN-PH');
    final tempInSensor = provider.getSensorById('SEN-IN-TEMP');

    final turbOutSensor = provider.getSensorById('SEN-IN-OUT-TURB');
    final phOutSensor = provider.getSensorById('SEN-IN-OUT-PH');
    final tempOutSensor = provider.getSensorById('SEN-IN-OUT-TEMP');

    final turbInletVal = (turbInSensor != null && turbInSensor.status != SensorStatus.offline)
        ? turbInSensor.currentValue
        : null;
    final phInletVal = (phInSensor != null && phInSensor.status != SensorStatus.offline)
        ? phInSensor.currentValue
        : null;
    final tempInletVal = (tempInSensor != null && tempInSensor.status != SensorStatus.offline)
        ? tempInSensor.currentValue
        : null;

    final turbOutText = (turbOutSensor == null || turbOutSensor.status == SensorStatus.offline)
        ? '-- NTU'
        : '${turbOutSensor.currentValue.toStringAsFixed(1)} NTU';
    final phOutText = (phOutSensor == null || phOutSensor.status == SensorStatus.offline)
        ? '-- pH'
        : '${phOutSensor.currentValue.toStringAsFixed(2)} pH';
    final tempOutText = (tempOutSensor == null || tempOutSensor.status == SensorStatus.offline)
        ? '--°C'
        : '${tempOutSensor.currentValue.toStringAsFixed(1)}°C';
    final reductionText = quality.isTurbidityValid
        ? '${quality.turbidityReductionPercent.toStringAsFixed(1)}% Reduksi'
        : '--% Reduksi';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const AppBarHeader(
        title: 'Outlet Monitoring',
        subtitle: 'Kualitas Air Hasil Filtrasi',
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
          padding: const EdgeInsets.fromLTRB(16.0, 6.0, 16.0, 14.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Summary Header Overview Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.borderLight),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.techBlue.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.output_rounded,
                            color: AppColors.techBlue,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Jalur Outlet (Air Hasil)',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppColors.navyBlue,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.statusNormalBg,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: AppColors.statusNormalBorder),
                          ),
                          child: Text(
                            reductionText,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppColors.statusNormal,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    const SizedBox(height: 10),

                    // Quick Glance 3-Metric Grid
                    Row(
                      children: [
                        _buildQuickMetric('Kekeruhan Outlet', turbOutText, AppColors.techBlue),
                        _buildDivider(),
                        _buildQuickMetric('pH Air Olahan', phOutText, AppColors.statusNormal),
                        _buildDivider(),
                        _buildQuickMetric('Suhu Air Olahan', tempOutText, const Color(0xFFF97316)),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // 3 Detailed Outlet Sensor Cards
              ...outletSensors.map((sensor) {
                double? compVal;
                if (sensor.type == SensorType.turbidityOutlet) {
                  compVal = turbInletVal;
                } else if (sensor.type == SensorType.phOutlet) {
                  compVal = phInletVal;
                } else if (sensor.type == SensorType.temperatureOutlet) {
                  compVal = tempInletVal;
                }

                return Padding(
                  padding: const EdgeInsets.only(bottom: 12.0),
                  child: SensorMonitoringCard(
                    sensor: sensor,
                    inletComparisonValue: compVal,
                  ),
                );
              }),

              // Bottom padding for Floating Pill Bottom Nav
              const SizedBox(height: 85),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDivider() {
    return Container(
      width: 1,
      height: 24,
      color: AppColors.borderLight,
    );
  }

  Widget _buildQuickMetric(String label, String value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              color: AppColors.textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
