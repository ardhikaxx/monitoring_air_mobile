import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/platform_3d_support.dart';

/// Non-interactive 3D viewer for the multimedia IoT water filter unit.
///
/// Automatically sweeps smoothly across a 70-degree front arc while blocking
/// manual touch/pointer camera manipulation so dashboard scrolling remains fluid.
class IotFilter3dViewer extends StatelessWidget {
  static const String defaultViewerId = 'iot-filter-3d-viewer';
  static const String nonInteractiveCss =
      'model-viewer { pointer-events: none; user-select: none; '
      '-webkit-user-select: none; -webkit-touch-callout: none; }';

  final String modelAssetPath;
  final double height;
  final double centerThetaDeg;
  final double sweepDegrees;
  final double initialThetaDeg;
  final double phiDeg;
  final double radiusPercent;
  final Duration sweepCycleDuration;

  const IotFilter3dViewer({
    super.key,
    this.modelAssetPath = 'assets/models/filter_multimedia_iot.glb',
    this.height = 180,
    this.centerThetaDeg = 0,
    this.sweepDegrees = 70,
    this.initialThetaDeg = 32,
    this.phiDeg = 74,
    this.radiusPercent = 72,
    this.sweepCycleDuration = const Duration(seconds: 16),
  }) : assert(sweepDegrees > 0 && sweepDegrees <= 360);

  double get _amplitudeDeg => sweepDegrees / 2;

  double get minThetaDeg => centerThetaDeg - _amplitudeDeg;

  double get maxThetaDeg => centerThetaDeg + _amplitudeDeg;

  String get initialCameraOrbit =>
      '${_formatNumber(initialThetaDeg.clamp(minThetaDeg, maxThetaDeg))}deg '
      '${_formatNumber(phiDeg)}deg ${_formatNumber(radiusPercent)}%';

  String get minCameraOrbit => '${_formatNumber(minThetaDeg)}deg auto 45%';

  String get maxCameraOrbit => '${_formatNumber(maxThetaDeg)}deg auto auto';

  /// Computes the phase offset (radians) so the sine sweep starts at [initialThetaDeg].
  static double computeInitialPhaseRadians({
    required double centerThetaDeg,
    required double sweepDegrees,
    required double initialThetaDeg,
  }) {
    final amplitude = sweepDegrees / 2;
    if (amplitude <= 0) return 0;
    final normalized = ((initialThetaDeg - centerThetaDeg) / amplitude).clamp(
      -1.0,
      1.0,
    );
    return math.asin(normalized);
  }

  /// Computes the camera azimuth angle in degrees at [elapsedMs] along the smooth 70° sweep.
  static double computeSweepThetaDeg({
    required double elapsedMs,
    double centerThetaDeg = 0,
    double sweepDegrees = 70,
    double initialThetaDeg = 32,
    Duration sweepCycleDuration = const Duration(seconds: 16),
  }) {
    final amplitude = sweepDegrees / 2;
    final periodMs = sweepCycleDuration.inMilliseconds;
    if (amplitude <= 0 || periodMs <= 0) {
      return centerThetaDeg;
    }
    final omega = (2 * math.pi) / periodMs;
    final phase = computeInitialPhaseRadians(
      centerThetaDeg: centerThetaDeg,
      sweepDegrees: sweepDegrees,
      initialThetaDeg: initialThetaDeg,
    );
    final raw = centerThetaDeg + amplitude * math.sin(elapsedMs * omega + phase);
    return raw.clamp(centerThetaDeg - amplitude, centerThetaDeg + amplitude);
  }

  /// Generates the inline JavaScript driving the smooth 70-degree camera sweep.
  static String buildAutoSweepScript({
    String viewerId = defaultViewerId,
    double centerThetaDeg = 0,
    double sweepDegrees = 70,
    double initialThetaDeg = 32,
    double phiDeg = 74,
    double radiusPercent = 72,
    Duration sweepCycleDuration = const Duration(seconds: 16),
  }) {
    final amplitude = sweepDegrees / 2;
    final minTheta = centerThetaDeg - amplitude;
    final maxTheta = centerThetaDeg + amplitude;
    final periodMs = sweepCycleDuration.inMilliseconds;
    final initialPhase = computeInitialPhaseRadians(
      centerThetaDeg: centerThetaDeg,
      sweepDegrees: sweepDegrees,
      initialThetaDeg: initialThetaDeg,
    );
    final phiAndRadius =
        '${_formatNumber(phiDeg)}deg ${_formatNumber(radiusPercent)}%';

    return '''
(function () {
  var viewer = document.getElementById('$viewerId');
  if (!viewer) return;

  var centerDeg = ${centerThetaDeg.toStringAsFixed(3)};
  var amplitudeDeg = ${amplitude.toStringAsFixed(3)};
  var minThetaDeg = ${minTheta.toStringAsFixed(3)};
  var maxThetaDeg = ${maxTheta.toStringAsFixed(3)};
  var periodMs = ${periodMs.toDouble().toStringAsFixed(1)};
  var omega = periodMs > 0 ? (2 * Math.PI) / periodMs : 0;
  var initialPhase = ${initialPhase.toStringAsFixed(6)};
  var phiAndRadius = '$phiAndRadius';

  var started = false;
  var lastTime = null;
  var elapsedMs = 0;

  function applyOrbit(thetaDeg) {
    var clamped = Math.max(minThetaDeg, Math.min(maxThetaDeg, thetaDeg));
    viewer.cameraOrbit = clamped.toFixed(3) + 'deg ' + phiAndRadius;
  }

  function tick(now) {
    if (lastTime !== null && !document.hidden) {
      var dt = Math.min(now - lastTime, 100);
      elapsedMs += dt;
    }
    lastTime = now;
    var theta = centerDeg + amplitudeDeg * Math.sin(elapsedMs * omega + initialPhase);
    applyOrbit(theta);
    requestAnimationFrame(tick);
  }

  function startLoop() {
    if (started) return;
    started = true;
    applyOrbit(centerDeg + amplitudeDeg * Math.sin(initialPhase));
    requestAnimationFrame(tick);
  }

  if (viewer.loaded) {
    startLoop();
  } else {
    viewer.addEventListener('load', startLoop, { once: true });
    if (window.customElements && customElements.whenDefined) {
      customElements.whenDefined('model-viewer').then(function () {
        if (viewer.loaded) {
          startLoop();
        }
      });
    }
  }
})();
''';
  }

  static String _formatNumber(double value) {
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: IgnorePointer(
        ignoring: true,
        child: is3dViewerSupported
            ? ModelViewer(
                id: defaultViewerId,
                src: modelAssetPath,
                alt: 'Model 3D Filter Multimedia IoT',
                backgroundColor: Colors.transparent,
                cameraControls: false,
                disablePan: true,
                disableTap: true,
                disableZoom: true,
                touchAction: TouchAction.panY,
                autoRotate: false,
                interactionPrompt: InteractionPrompt.none,
                cameraOrbit: initialCameraOrbit,
                cameraTarget: '0m -0.03m 0m',
                minCameraOrbit: minCameraOrbit,
                maxCameraOrbit: maxCameraOrbit,
                interpolationDecay: 50,
                exposure: 1.05,
                loading: Loading.eager,
                relatedCss: nonInteractiveCss,
                relatedJs: buildAutoSweepScript(
                  viewerId: defaultViewerId,
                  centerThetaDeg: centerThetaDeg,
                  sweepDegrees: sweepDegrees,
                  initialThetaDeg: initialThetaDeg,
                  phiDeg: phiDeg,
                  radiusPercent: radiusPercent,
                  sweepCycleDuration: sweepCycleDuration,
                ),
                debugLogging: false,
              )
            : const Center(
                child: Icon(
                  Icons.view_in_ar_rounded,
                  size: 48,
                  color: AppColors.techBlue,
                ),
              ),
      ),
    );
  }
}
