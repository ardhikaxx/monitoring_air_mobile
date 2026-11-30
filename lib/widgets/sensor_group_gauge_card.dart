import 'package:material_ui/material_ui.dart';
import '../core/constants/app_colors.dart';
import '../models/sensor_model.dart';
import '../models/sensor_reading_model.dart';
import 'sensor_radial_arc_gauge.dart';

/// Dashboard card displaying numeric sensor values for an Inlet or Outlet group without gauges.
class SensorGroupGaugeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<SensorModel> sensors;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;

  const SensorGroupGaugeCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.sensors,
    required this.icon,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderLight),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Icon(icon, color: accentColor, size: 17),
                ),
                const SizedBox(width: 10),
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
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_rounded,
                  size: 16,
                  color: AppColors.textMuted,
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildValuesGrid(),
          ],
        ),
      ),
    );
  }

  Widget _buildValuesGrid() {
    if (sensors.length == 3) {
      return Row(
        children: [
          for (int i = 0; i < sensors.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _buildSensorValueTile(sensors[i])),
          ],
        ],
      );
    }

    final rows = <Widget>[];
    for (int i = 0; i < sensors.length; i += 2) {
      final rowSensors = sensors.skip(i).take(2).toList();
      if (rows.isNotEmpty) {
        rows.add(const SizedBox(height: 8));
      }
      rows.add(
        Row(
          children: [
            for (int j = 0; j < 2; j++) ...[
              if (j > 0) const SizedBox(width: 8),
              if (j < rowSensors.length)
                Expanded(child: _buildSensorValueTile(rowSensors[j]))
              else
                const Expanded(child: SizedBox.shrink()),
            ],
          ],
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _buildSensorValueTile(SensorModel sensor) {
    final sensorColor = SensorGaugeConfig.colorForSensor(sensor.type);
    final label = SensorGaugeConfig.shortLabelForSensor(sensor.type);
    final isOffline = sensor.status == SensorStatus.offline;
    final formattedValue = isOffline ? '--' : _formatNumber(sensor);
    final unit = _formatUnit(sensor);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: sensorColor.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: isOffline ? AppColors.statusOffline : sensorColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    formattedValue,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: isOffline ? AppColors.textMuted : sensorColor,
                      letterSpacing: -0.5,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    unit,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textMuted,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatNumber(SensorModel sensor) {
    switch (sensor.type) {
      case SensorType.turbidityInlet:
      case SensorType.turbidityOutlet:
        return sensor.currentValue.toStringAsFixed(1);
      case SensorType.phInlet:
      case SensorType.phOutlet:
        return sensor.currentValue.toStringAsFixed(2);
      case SensorType.flowRateInlet:
        return sensor.currentValue.toStringAsFixed(0);
      case SensorType.temperatureInlet:
      case SensorType.temperatureOutlet:
        return sensor.currentValue.toStringAsFixed(1);
    }
  }

  String _formatUnit(SensorModel sensor) {
    switch (sensor.type) {
      case SensorType.turbidityInlet:
      case SensorType.turbidityOutlet:
        return 'NTU';
      case SensorType.phInlet:
      case SensorType.phOutlet:
        return 'pH';
      case SensorType.flowRateInlet:
        return 'L/j';
      case SensorType.temperatureInlet:
      case SensorType.temperatureOutlet:
        return '°C';
    }
  }
}
