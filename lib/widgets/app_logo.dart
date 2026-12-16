import 'package:material_ui/material_ui.dart';

/// Displays the flat-colored AquaMonitor brand logo from bundled assets.
class AppLogo extends StatelessWidget {
  static const String assetPath = 'assets/app_logo.png';

  final double size;
  final bool showBadge;
  final Color? badgeBackgroundColor;
  final Color? badgeBorderColor;
  final double badgePadding;

  const AppLogo({
    super.key,
    this.size = 26,
    this.showBadge = false,
    this.badgeBackgroundColor,
    this.badgeBorderColor,
    this.badgePadding = 6,
  });

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
    );

    if (!showBadge) {
      return image;
    }

    final containerSize = size + (badgePadding * 2);
    return Container(
      width: containerSize,
      height: containerSize,
      padding: EdgeInsets.all(badgePadding),
      decoration: BoxDecoration(
        color: badgeBackgroundColor ?? Colors.white,
        shape: BoxShape.circle,
        border: badgeBorderColor != null
            ? Border.all(color: badgeBorderColor!, width: 1.2)
            : null,
      ),
      child: Center(child: image),
    );
  }
}
