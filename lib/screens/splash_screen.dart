import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import '../core/constants/app_colors.dart';
import '../widgets/app_logo.dart';
import 'main_navigation_shell.dart';

class _SpineNode {
  final double x;
  final double y;
  final double radius;

  const _SpineNode(this.x, this.y, this.radius);
}

/// Animated splash screen where three parallel water waves enter from the
/// far-left edge of the screen and flow proportionally along the exact curves
/// of the AquaMonitor logo before transitioning to the Dashboard.
class SplashScreen extends StatefulWidget {
  final Duration duration;
  final WidgetBuilder? nextScreenBuilder;

  const SplashScreen({
    super.key,
    this.duration = const Duration(milliseconds: 2800),
    this.nextScreenBuilder,
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const double _logoSize = 180.0;

  static const List<String> _layerAssets = [
    'assets/splash/wave_bottom.png',
    'assets/splash/wave_middle.png',
    'assets/splash/wave_main.png',
    'assets/splash/wave_crest.png',
    'assets/splash/droplet_large.png',
    'assets/splash/droplet_small.png',
    'assets/splash/droplet_top.png',
  ];

  // Exact pixel-traced variable-radius spines in 512x512 logo space
  static const List<_SpineNode> _waveBottomSpine = [
    _SpineNode(72, 356, 18),
    _SpineNode(104, 369, 34),
    _SpineNode(132, 387, 36),
    _SpineNode(160, 409, 28),
    _SpineNode(188, 431, 18),
    _SpineNode(216, 446, 10),
    _SpineNode(260, 456, 8),
  ];

  static const List<_SpineNode> _waveMiddleSpine = [
    _SpineNode(44, 314, 15),
    _SpineNode(76, 300, 24),
    _SpineNode(104, 293, 26),
    _SpineNode(132, 301, 30),
    _SpineNode(160, 321, 40),
    _SpineNode(188, 344, 46),
    _SpineNode(216, 365, 45),
    _SpineNode(244, 380, 43),
    _SpineNode(272, 391, 42),
    _SpineNode(300, 396, 40),
    _SpineNode(328, 398, 39),
    _SpineNode(356, 395, 38),
    _SpineNode(384, 386, 35),
    _SpineNode(412, 369, 30),
    _SpineNode(440, 344, 24),
    _SpineNode(472, 304, 14),
  ];

  static const List<_SpineNode> _waveMainSpine = [
    _SpineNode(32, 232, 42),
    _SpineNode(54, 222, 50),
    _SpineNode(78, 209, 52),
    _SpineNode(104, 203, 52),
    _SpineNode(132, 206, 52),
    _SpineNode(160, 213, 52),
    _SpineNode(188, 225, 54),
    _SpineNode(216, 240, 56),
    _SpineNode(244, 256, 56),
    _SpineNode(272, 271, 55),
    _SpineNode(300, 283, 52),
    _SpineNode(328, 290, 48),
    _SpineNode(360, 290, 46),
    _SpineNode(398, 282, 48),
    _SpineNode(434, 258, 54),
    _SpineNode(458, 222, 48),
    _SpineNode(458, 178, 38),
    _SpineNode(438, 144, 32),
    _SpineNode(405, 130, 28),
    _SpineNode(372, 132, 25),
    _SpineNode(346, 152, 24),
    _SpineNode(330, 178, 22),
  ];

  static const List<_SpineNode> _waveCrestSpine = [
    _SpineNode(302, 78, 22),
    _SpineNode(328, 76, 22),
    _SpineNode(356, 72, 18),
    _SpineNode(384, 73, 14),
    _SpineNode(422, 86, 10),
  ];

  late final AnimationController _controller;
  bool _navigated = false;
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _navigateToDashboard();
      }
    });

    _controller.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      precacheImage(const AssetImage(AppLogo.assetPath), context);
      for (final asset in _layerAssets) {
        precacheImage(AssetImage(asset), context);
      }
    }
  }

  Future<void> _navigateToDashboard() async {
    if (_navigated || !mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (_navigated || !mounted) return;
    _navigated = true;

    final builder =
        widget.nextScreenBuilder ?? (_) => const MainNavigationShell();

    await Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: child,
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _rawProgress(double begin, double end) {
    return ((_controller.value - begin) / (end - begin)).clamp(0.0, 1.0);
  }

  double _easedProgress(double begin, double end, Curve curve) {
    return curve.transform(_rawProgress(begin, end));
  }

  Widget _buildSpineFlowWave({
    required String assetPath,
    required List<_SpineNode> spine512,
    required double begin,
    required double end,
    Curve curve = Curves.easeInOutCubic,
  }) {
    final p = _easedProgress(begin, end, curve);
    if (p <= 0.001) return const SizedBox.shrink();

    return ClipPath(
      clipper: _WaveSpineClipper(
        progress: p,
        spine512: spine512,
      ),
      child: Image.asset(
        assetPath,
        width: _logoSize,
        height: _logoSize,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      ),
    );
  }

  Widget _buildDropletPop({
    required String assetPath,
    required double begin,
    required double end,
    required Alignment centerAlignment,
  }) {
    final raw = _rawProgress(begin, end);
    if (raw <= 0.001) return const SizedBox.shrink();

    final scale = Curves.easeOutBack.transform(raw);
    final opacity = (raw / 0.22).clamp(0.0, 1.0);

    return Opacity(
      opacity: opacity,
      child: Transform.scale(
        scale: scale,
        alignment: centerAlignment,
        child: Image.asset(
          assetPath,
          width: _logoSize,
          height: _logoSize,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            final textReveal = _easedProgress(0.60, 0.88, Curves.easeOutCubic);
            final barProgress = _easedProgress(0.04, 0.96, Curves.easeInOut);
            final unifiedLogoOpacity = _rawProgress(0.89, 0.95);

            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: _logoSize,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Stage 1: Parallel sleek waves entering from the far-left edge
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _IncomingLeftWavesPainter(
                              progress: t,
                              logoSize: _logoSize,
                            ),
                          ),
                        ),
                        // Stage 2: Exact logo waves sculpted with proportional variable thickness
                        SizedBox(
                          width: _logoSize,
                          height: _logoSize,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              _buildSpineFlowWave(
                                assetPath: 'assets/splash/wave_bottom.png',
                                spine512: _waveBottomSpine,
                                begin: 0.21,
                                end: 0.49,
                              ),
                              _buildSpineFlowWave(
                                assetPath: 'assets/splash/wave_middle.png',
                                spine512: _waveMiddleSpine,
                                begin: 0.24,
                                end: 0.60,
                              ),
                              _buildSpineFlowWave(
                                assetPath: 'assets/splash/wave_main.png',
                                spine512: _waveMainSpine,
                                begin: 0.27,
                                end: 0.75,
                              ),
                              _buildSpineFlowWave(
                                assetPath: 'assets/splash/wave_crest.png',
                                spine512: _waveCrestSpine,
                                begin: 0.66,
                                end: 0.84,
                                curve: Curves.easeOutCubic,
                              ),
                              _buildDropletPop(
                                assetPath: 'assets/splash/droplet_large.png',
                                begin: 0.72,
                                end: 0.85,
                                centerAlignment: const Alignment(0.037, -0.479),
                              ),
                              _buildDropletPop(
                                assetPath: 'assets/splash/droplet_small.png',
                                begin: 0.77,
                                end: 0.90,
                                centerAlignment: const Alignment(-0.195, -0.598),
                              ),
                              _buildDropletPop(
                                assetPath: 'assets/splash/droplet_top.png',
                                begin: 0.82,
                                end: 0.94,
                                centerAlignment: const Alignment(-0.045, -0.740),
                              ),
                              Opacity(
                                opacity: unifiedLogoOpacity,
                                child: const AppLogo(size: _logoSize),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28.0),
                    child: Opacity(
                      opacity: textReveal,
                      child: Transform.translate(
                        offset: Offset(0, 14 * (1.0 - textReveal)),
                        child: Column(
                          children: [
                            const Text(
                              'AquaMonitor',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navyBlue,
                                letterSpacing: -0.6,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'IoT Water Treatment System',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                                letterSpacing: 0.1,
                              ),
                            ),
                            const SizedBox(height: 24),
                            SizedBox(
                              width: 140,
                              height: 4,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: Stack(
                                  children: [
                                    Container(color: AppColors.lightTechBlue),
                                    FractionallySizedBox(
                                      widthFactor: barProgress,
                                      child: Container(
                                        color: AppColors.techBlue,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Draws three parallel, cleanly spaced flat-colored water waves sweeping in
/// from the far-left screen edge into the logo's exact left entry points.
class _IncomingLeftWavesPainter extends CustomPainter {
  final double progress;
  final double logoSize;

  const _IncomingLeftWavesPainter({
    required this.progress,
    required this.logoSize,
  });

  double _interval(double begin, double end, Curve curve) {
    final t = ((progress - begin) / (end - begin)).clamp(0.0, 1.0);
    return curve.transform(t);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final lx = (size.width - logoSize) / 2.0;
    final ly = (size.height - logoSize) / 2.0;
    final scale = logoSize / 512.0;

    // 1. Bottom cyan stream -> arrives smoothly at (76, 358)
    _drawSleekWave(
      canvas: canvas,
      entry: Offset(lx + 76.0 * scale, ly + 358.0 * scale),
      widthHead: 32.0 * scale,
      color: AppColors.accentCyan,
      headT: _interval(0.00, 0.24, Curves.easeOutCubic),
      tailT: _interval(0.11, 0.33, Curves.easeInOutCubic),
      slopeOffsetY: 6.0,
      waveAmp: 4.5,
      phase: 0.4,
    );

    // 2. Middle techBlue stream -> arrives smoothly at (52, 310)
    _drawSleekWave(
      canvas: canvas,
      entry: Offset(lx + 52.0 * scale, ly + 310.0 * scale),
      widthHead: 30.0 * scale,
      color: AppColors.techBlue,
      headT: _interval(0.02, 0.26, Curves.easeOutCubic),
      tailT: _interval(0.13, 0.35, Curves.easeInOutCubic),
      slopeOffsetY: 6.0,
      waveAmp: 4.5,
      phase: 0.4,
    );

    // 3. Main navyBlue stream -> arrives smoothly at (44, 228)
    _drawSleekWave(
      canvas: canvas,
      entry: Offset(lx + 44.0 * scale, ly + 228.0 * scale),
      widthHead: 68.0 * scale,
      color: AppColors.navyBlue,
      headT: _interval(0.04, 0.28, Curves.easeOutCubic),
      tailT: _interval(0.15, 0.37, Curves.easeInOutCubic),
      slopeOffsetY: 6.0,
      waveAmp: 5.0,
      phase: 0.4,
    );
  }

  void _drawSleekWave({
    required Canvas canvas,
    required Offset entry,
    required double widthHead,
    required Color color,
    required double headT,
    required double tailT,
    required double slopeOffsetY,
    required double waveAmp,
    required double phase,
  }) {
    if (headT <= 0.005 || tailT >= 0.98) return;

    const double startX = -14.0;
    final hx = startX + (entry.dx - startX) * headT;
    final tx = startX + (entry.dx - startX) * tailT;
    if (hx <= tx + 2.0) return;

    const int steps = 36;
    final topPts = <Offset>[];
    final botPts = <Offset>[];

    for (int i = 0; i <= steps; i++) {
      final f = i / steps;
      final x = tx + (hx - tx) * f;
      final p = ((x - startX) / math.max(1.0, entry.dx - startX)).clamp(0.0, 1.0);
      final y = entry.dy +
          slopeOffsetY * (1.0 - p) +
          math.sin(p * math.pi * 2.0 + phase) * waveAmp * (1.0 - p);

      // Monotonic smooth taper from sleek tail (0.18) to head (1.0) without bulge
      final halfW = (widthHead * 0.5) * (0.18 + 0.82 * math.pow(f, 0.75));
      topPts.add(Offset(x, y - halfW));
      botPts.add(Offset(x, y + halfW));
    }

    final path = Path()..moveTo(topPts.first.dx, topPts.first.dy);
    for (int i = 1; i < topPts.length; i++) {
      path.lineTo(topPts[i].dx, topPts[i].dy);
    }
    final headR = (botPts.last.dy - topPts.last.dy) * 0.5;
    path.arcToPoint(
      botPts.last,
      radius: Radius.circular(math.max(1.0, headR)),
      clockwise: true,
    );
    for (int i = botPts.length - 2; i >= 0; i--) {
      path.lineTo(botPts[i].dx, botPts[i].dy);
    }
    final tailR = (botPts.first.dy - topPts.first.dy) * 0.5;
    path.arcToPoint(
      topPts.first,
      radius: Radius.circular(math.max(1.0, tailR)),
      clockwise: true,
    );
    path.close();

    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _IncomingLeftWavesPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.logoSize != logoSize;
  }
}

/// Clips a wave layer progressively along its exact variable-thickness spine
/// so each section is revealed cleanly at its true proportional width.
class _WaveSpineClipper extends CustomClipper<Path> {
  final double progress;
  final List<_SpineNode> spine512;

  const _WaveSpineClipper({
    required this.progress,
    required this.spine512,
  });

  @override
  Path getClip(Size size) {
    if (progress <= 0.001 || spine512.length < 2) return Path();
    if (progress >= 0.995) {
      return Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    }

    final scale = size.width / 512.0;
    final segLengths = <double>[];
    double totalLen = 0.0;
    for (int i = 0; i < spine512.length - 1; i++) {
      final a = spine512[i];
      final b = spine512[i + 1];
      final dx = (b.x - a.x) * scale;
      final dy = (b.y - a.y) * scale;
      final len = math.sqrt(dx * dx + dy * dy);
      segLengths.add(len);
      totalLen += len;
    }

    final targetLen = totalLen * progress;
    if (targetLen <= 0.5) return Path();

    final clipPath = ui.Path()..fillType = PathFillType.nonZero;
    double acc = 0.0;

    for (int i = 0; i < segLengths.length; i++) {
      final segLen = segLengths[i];
      if (acc >= targetLen) break;

      final a = spine512[i];
      final b = spine512[i + 1];
      final segFrac = ((targetLen - acc) / math.max(segLen, 1e-6)).clamp(0.0, 1.0);
      final steps = math.max(2, (segLen * segFrac / 2.2).ceil());

      for (int k = 0; k <= steps; k++) {
        final t = (k / steps) * segFrac;
        final cx = (a.x + (b.x - a.x) * t) * scale;
        final cy = (a.y + (b.y - a.y) * t) * scale;
        final r = (a.radius + (b.radius - a.radius) * t) * scale;
        clipPath.addOval(
          Rect.fromCircle(center: Offset(cx, cy), radius: r),
        );
      }

      acc += segLen;
    }

    return clipPath;
  }

  @override
  bool shouldReclip(covariant _WaveSpineClipper oldClipper) {
    return oldClipper.progress != progress;
  }
}
