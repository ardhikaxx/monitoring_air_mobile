import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../core/constants/app_colors.dart';
import '../models/sensor_model.dart';
import '../providers/sensor_simulation_provider.dart';
import 'sensor_radial_arc_gauge.dart';

enum ChartParameter {
  turbidity,
  ph,
  temperature,
  flowRate;

  String get label {
    switch (this) {
      case ChartParameter.turbidity:
        return 'Kekeruhan (NTU)';
      case ChartParameter.ph:
        return 'Derajat pH';
      case ChartParameter.temperature:
        return 'Suhu (°C)';
      case ChartParameter.flowRate:
        return 'Flow Rate (L/j)';
    }
  }
}

class MonitoringChartCard extends StatefulWidget {
  const MonitoringChartCard({super.key});

  @override
  State<MonitoringChartCard> createState() => _MonitoringChartCardState();
}

class _MonitoringChartCardState extends State<MonitoringChartCard> {
  ChartParameter _selectedParameter = ChartParameter.turbidity;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SensorSimulationProvider>();

    SensorModel? inletSensor;
    SensorModel? outletSensor;

    switch (_selectedParameter) {
      case ChartParameter.turbidity:
        inletSensor = provider.getSensorById('SEN-IN-TURB');
        outletSensor = provider.getSensorById('SEN-IN-OUT-TURB');
        break;
      case ChartParameter.ph:
        inletSensor = provider.getSensorById('SEN-IN-PH');
        outletSensor = provider.getSensorById('SEN-IN-OUT-PH');
        break;
      case ChartParameter.temperature:
        inletSensor = provider.getSensorById('SEN-IN-TEMP');
        outletSensor = provider.getSensorById('SEN-IN-OUT-TEMP');
        break;
      case ChartParameter.flowRate:
        inletSensor = provider.getSensorById('SEN-IN-FLOW');
        outletSensor = null;
        break;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Header
          Row(
            children: [
              const Expanded(
                child: Row(
                  children: [
                    Icon(Icons.speed_rounded, color: AppColors.techBlue, size: 18),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Grafik Gauge Parameter',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.navyBlue,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Current Reading Info Tag
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  outletSensor != null
                      ? 'In: ${inletSensor?.currentValue} • Out: ${outletSensor.currentValue}'
                      : 'In: ${inletSensor?.currentValue} ${inletSensor?.unit}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppColors.navyBlue,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Parameter Selection Row
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ChartParameter.values.map((param) {
                final isSelected = _selectedParameter == param;
                return Padding(
                  padding: const EdgeInsets.only(right: 6.0),
                  child: ChoiceChip(
                    label: Text(param.label),
                    selected: isSelected,
                    selectedColor: AppColors.techBlue,
                    labelStyle: TextStyle(
                      color: isSelected ? Colors.white : AppColors.textPrimary,
                      fontSize: 11,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    ),
                    onSelected: (selected) {
                      if (selected) {
                        setState(() => _selectedParameter = param);
                      }
                    },
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 12),

          // Gauge Display Section
          _buildGaugeSection(inletSensor, outletSensor),
        ],
      ),
    );
  }

  Widget _buildGaugeSection(
    SensorModel? inletSensor,
    SensorModel? outletSensor,
  ) {
    if (inletSensor == null) {
      return const SizedBox(
        height: 130,
        child: Center(
          child: Text(
            'Data sensor tidak tersedia.',
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
        ),
      );
    }

    if (outletSensor == null) {
      return _buildGaugeTile(
        label: 'Inlet (Air Baku)',
        sensor: inletSensor,
        isSingle: true,
      );
    }

    return Row(
      children: [
        Expanded(
          child: _buildGaugeTile(
            label: 'Inlet (Air Baku)',
            sensor: inletSensor,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildGaugeTile(
            label: 'Outlet (Air Olahan)',
            sensor: outletSensor,
          ),
        ),
      ],
    );
  }

  Widget _buildGaugeTile({
    required String label,
    required SensorModel sensor,
    bool isSingle = false,
  }) {
    final config = SensorGaugeConfig.forSensor(sensor);
    final sensorColor = SensorGaugeConfig.colorForSensor(sensor.type);
    final decimals = config.decimalDigits == 2 ? 1 : 0;
    final targetRange =
        '${config.targetMin.toStringAsFixed(decimals)}–${config.targetMax.toStringAsFixed(decimals)} ${sensor.unit}';

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: sensorColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyBlue,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final maxGaugeWidth = isSingle ? 210.0 : 185.0;
              final gaugeWidth = constraints.maxWidth.clamp(110.0, maxGaugeWidth);
              final gaugeHeight = gaugeWidth * 0.65;

              return Center(
                child: SensorRadialArcGauge.fromSensor(
                  sensor: sensor,
                  customArcColor: sensorColor,
                  width: gaugeWidth,
                  height: gaugeHeight,
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          Text(
            'Target: $targetRange',
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
