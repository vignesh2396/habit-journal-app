import 'package:flutter/material.dart';

/// Design tokens derived from our clean-room study of the reference demo.
///
/// Exact values (light mode):
/// - Canvas background: `#F9F9F9`
/// - Card surface: `#FFFFFF`, radius `4px`, shadow `0 1px 3px rgba(0,0,0,0.12)`
/// - Primary text: `#121212`
/// - Secondary text: `#616161` / `#4A5565`
/// - Unchecked / muted icon: `#BDBDBD`
/// - Primary check accent: `#1976D2`
/// - Calendar / heatmap / chart accent: `#5898D4`
/// - Empty heatmap tile: `#DEDEDE`, label `#646464`
class AppTokens {
  AppTokens._();

  // Light palette
  static const Color lightCanvas = Color(0xFFF9F9F9);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightText = Color(0xFF121212);
  static const Color lightTextSecondary = Color(0xFF616161);
  static const Color lightTextMuted = Color(0xFF4A5565);
  static const Color lightIconMuted = Color(0xFFBDBDBD);
  static const Color lightBorder = Color(0xFFEAEAEA);
  static const Color lightTileEmpty = Color(0xFFDEDEDE);
  static const Color lightTileEmptyText = Color(0xFF646464);
  static const Color lightShadow = Color(0x1F000000); // rgba(0,0,0,0.12)

  // Dark palette (anchored on captured `--background-color: #121212`)
  static const Color darkCanvas = Color(0xFF121212);
  static const Color darkSurface = Color(0xFF1D1D1D);
  static const Color darkSurfaceHigh = Color(0xFF262626);
  static const Color darkText = Color(0xFFECECEC);
  static const Color darkTextSecondary = Color(0xFFA0A0A0);
  static const Color darkIconMuted = Color(0xFF5F6368);
  static const Color darkBorder = Color(0xFF2E2E2E);
  static const Color darkTileEmpty = Color(0xFF2A2A2A);
  static const Color darkTileEmptyText = Color(0xFF9E9E9E);

  // Brand / semantic accents
  static const Color primaryBlue = Color(0xFF1976D2);
  static const Color chartBlue = Color(0xFF5898D4);
  static const Color skipAmber = Color(0xFFF2C037);
  static const Color successGreen = Color(0xFF22C55E);
  static const Color dangerRed = Color(0xFFC10015);
  static const Color tealAccent = Color(0xFF26A69A);

  // Geometry
  static const double cardRadius = 4.0;
  static const double tileRadius = 3.0;
  static const double listMaxWidth = 380.0;
  static const double detailMaxWidth = 350.0;
  static const double navRailBreakpoint = 900.0;

  static List<BoxShadow> cardShadow(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return const [
        BoxShadow(
          color: Color(0x40000000),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
      ];
    }
    return const [
      BoxShadow(
        color: lightShadow,
        blurRadius: 3,
        offset: Offset(0, 1),
      ),
    ];
  }

  static Color parseHex(String hex, {Color fallback = primaryBlue}) {
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final val = int.tryParse('FF$cleaned', radix: 16);
      if (val != null) return Color(val);
    } else if (cleaned.length == 8) {
      final val = int.tryParse(cleaned, radix: 16);
      if (val != null) return Color(val);
    }
    return fallback;
  }
}

ThemeData buildAppTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final canvas = isDark ? AppTokens.darkCanvas : AppTokens.lightCanvas;
  final surface = isDark ? AppTokens.darkSurface : AppTokens.lightSurface;
  final onSurface = isDark ? AppTokens.darkText : AppTokens.lightText;
  final onSurfaceVariant =
      isDark ? AppTokens.darkTextSecondary : AppTokens.lightTextSecondary;
  final border = isDark ? AppTokens.darkBorder : AppTokens.lightBorder;
  final primary = isDark ? AppTokens.chartBlue : AppTokens.primaryBlue;

  final colorScheme = ColorScheme(
    brightness: brightness,
    primary: primary,
    onPrimary: Colors.white,
    secondary: AppTokens.chartBlue,
    onSecondary: Colors.white,
    error: AppTokens.dangerRed,
    onError: Colors.white,
    surface: surface,
    onSurface: onSurface,
    surfaceContainerLowest: canvas,
    surfaceContainerLow: surface,
    surfaceContainer: isDark ? AppTokens.darkSurfaceHigh : const Color(0xFFF3F4F6),
    surfaceContainerHigh: isDark ? const Color(0xFF303030) : const Color(0xFFECEEEF),
    outline: border,
    outlineVariant: border,
    onSurfaceVariant: onSurfaceVariant,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: canvas,
    fontFamily: 'Roboto',
    appBarTheme: AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 24,
        fontWeight: FontWeight.w400,
        color: onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
      ),
    ),
    dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
    textTheme: TextTheme(
      headlineSmall: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 24,
        fontWeight: FontWeight.w400,
        color: onSurface,
      ),
      titleMedium: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 16,
        fontWeight: FontWeight.w400,
        color: onSurface,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: onSurface,
      ),
      bodySmall: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: onSurfaceVariant,
      ),
      labelSmall: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 11.9,
        fontWeight: FontWeight.w500,
        color: onSurfaceVariant,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: surface,
      elevation: 3,
      shadowColor: AppTokens.lightShadow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
      ),
      textStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: onSurface,
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: surface,
      indicatorColor: primary.withValues(alpha: 0.14),
      selectedIconTheme: IconThemeData(color: primary, size: 22),
      unselectedIconTheme: IconThemeData(color: onSurfaceVariant, size: 22),
      selectedLabelTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: primary,
      ),
      unselectedLabelTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: onSurfaceVariant,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: primary.withValues(alpha: 0.14),
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      height: 64,
      iconTheme: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return IconThemeData(color: primary, size: 22);
        }
        return IconThemeData(color: onSurfaceVariant, size: 22);
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return TextStyle(
            fontFamily: 'Roboto',
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: primary,
          );
        }
        return TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: FontWeight.w400,
          color: onSurfaceVariant,
        );
      }),
    ),
  );
}

/// Clean card container matching the captured Beaver surface style.
class BeaverCard extends StatelessWidget {
  const BeaverCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(AppTokens.cardRadius);
    final container = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: radius,
        boxShadow: AppTokens.cardShadow(theme.brightness),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: padding,
            child: child,
          ),
        ),
      ),
    );
    return container;
  }
}
