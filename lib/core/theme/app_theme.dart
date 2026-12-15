import 'package:material_ui/material_ui.dart';

/// Custom semantic colors for the Broadcast Booth + ON AIR visual identity.
@immutable
class BoothColors extends ThemeExtension<BoothColors> {
  const BoothColors({
    required this.boothHeader,
    required this.onAir,
    required this.onAirSoft,
    required this.panel,
    required this.line,
    required this.muted,
    required this.selectedBg,
    required this.selectedFg,
  });

  final Color boothHeader;
  final Color onAir;
  final Color onAirSoft;
  final Color panel;
  final Color line;
  final Color muted;
  final Color selectedBg;
  final Color selectedFg;

  static const light = BoothColors(
    boothHeader: Color(0xFF1F2633),
    onAir: Color(0xFFE5484D),
    onAirSoft: Color(0xFFFDE8E8),
    panel: Color(0xFFF3F5F8),
    line: Color(0xFFDFE3EA),
    muted: Color(0xFF5C6475),
    selectedBg: Color(0xFF1F2633),
    selectedFg: Color(0xFFFFFFFF),
  );

  static const dark = BoothColors(
    boothHeader: Color(0xFF0B0E14),
    onAir: Color(0xFFE5484D),
    onAirSoft: Color(0xFF3A1A1C),
    panel: Color(0xFF1A1F29),
    line: Color(0xFF2A303C),
    muted: Color(0xFF9AA3B5),
    selectedBg: Color(0xFFE9ECF2),
    selectedFg: Color(0xFF12151C),
  );

  @override
  BoothColors copyWith({
    Color? boothHeader,
    Color? onAir,
    Color? onAirSoft,
    Color? panel,
    Color? line,
    Color? muted,
    Color? selectedBg,
    Color? selectedFg,
  }) {
    return BoothColors(
      boothHeader: boothHeader ?? this.boothHeader,
      onAir: onAir ?? this.onAir,
      onAirSoft: onAirSoft ?? this.onAirSoft,
      panel: panel ?? this.panel,
      line: line ?? this.line,
      muted: muted ?? this.muted,
      selectedBg: selectedBg ?? this.selectedBg,
      selectedFg: selectedFg ?? this.selectedFg,
    );
  }

  @override
  BoothColors lerp(ThemeExtension<BoothColors>? other, double t) {
    if (other is! BoothColors) return this;
    return BoothColors(
      boothHeader: Color.lerp(boothHeader, other.boothHeader, t)!,
      onAir: Color.lerp(onAir, other.onAir, t)!,
      onAirSoft: Color.lerp(onAirSoft, other.onAirSoft, t)!,
      panel: Color.lerp(panel, other.panel, t)!,
      line: Color.lerp(line, other.line, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      selectedBg: Color.lerp(selectedBg, other.selectedBg, t)!,
      selectedFg: Color.lerp(selectedFg, other.selectedFg, t)!,
    );
  }
}

extension BoothThemeX on BuildContext {
  BoothColors get booth => Theme.of(this).extension<BoothColors>()!;
}

class AppTheme {
  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: Color(0xFFE5484D),
      onPrimary: Colors.white,
      secondary: Color(0xFF1F2633),
      onSecondary: Colors.white,
      surface: Colors.white,
      onSurface: Color(0xFF151922),
      outline: Color(0xFFDFE3EA),
      surfaceContainerHighest: Color(0xFFF3F5F8),
    );
    return _base(scheme, BoothColors.light);
  }

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: Color(0xFFE5484D),
      onPrimary: Colors.white,
      secondary: Color(0xFFE9ECF2),
      onSecondary: Color(0xFF12151C),
      surface: Color(0xFF12151C),
      onSurface: Color(0xFFE9ECF2),
      outline: Color(0xFF2A303C),
      surfaceContainerHighest: Color(0xFF1A1F29),
    );
    return _base(scheme, BoothColors.dark);
  }

  static ThemeData _base(ColorScheme scheme, BoothColors booth) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      extensions: [booth],
      appBarTheme: AppBarTheme(
        backgroundColor: booth.boothHeader,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: booth.panel,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: booth.line),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: booth.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: booth.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: booth.onAir, width: 1.8),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: booth.onAir,
        thumbColor: booth.onAir,
        inactiveTrackColor: booth.line,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: booth.onAirSoft,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? booth.onAir : booth.muted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? booth.onAir : booth.muted,
          );
        }),
      ),
    );
  }
}
