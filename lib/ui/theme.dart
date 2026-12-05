import 'package:flutter/material.dart';

import '../core/formatting.dart';
import '../models/phase.dart';

/// The app's brand color (focus tomato).
final Color brandSeed = phaseColor(Phase.focus);

ColorScheme _scheme(Color seed, Brightness brightness) => ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      // Keep the seed's vividness instead of the default muted tones.
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    );

ThemeData buildTheme(Brightness brightness) {
  final scheme = _scheme(brandSeed, brightness);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    navigationBarTheme: const NavigationBarThemeData(
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
    ),
  );
}

/// Material 3 color schemes generated from each phase's color, so the timer
/// ring and Start button follow the phase in both light and dark mode with
/// accessible text contrast.
abstract final class PhasePalette {
  static final _cache = <(Phase, Brightness), ColorScheme>{};

  static ColorScheme of(BuildContext context, Phase phase) {
    final brightness = Theme.of(context).brightness;
    return _cache.putIfAbsent(
        (phase, brightness), () => _scheme(phaseColor(phase), brightness));
  }
}

/// Colors for charts. Marks use the focus color; text uses text inks only;
/// gridlines and axes are recessive hairlines.
class ChartColors {
  const ChartColors({
    required this.bar,
    required this.track,
    required this.grid,
    required this.axis,
    required this.goal,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.tooltip,
    required this.onTooltip,
  });

  final Color bar;
  final Color track;
  final Color grid;
  final Color axis;
  final Color goal;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color tooltip;
  final Color onTooltip;

  // Focus tomato for chart marks, checked with the dataviz palette validator
  // against the card surface (light #fff0ee, dark #261816): inside the
  // lightness band, above the chroma floor, and at least 3:1 contrast.
  // (Material's dark `primary` is too pale and gray for a mark.)
  static const _barLight = Color(0xFFAE291B);
  static const _barDark = Color(0xFFEF6A55);

  static ChartColors of(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final bar = dark ? _barDark : _barLight;
    return ChartColors(
      bar: bar,
      // A meter's track is a lighter step of the same hue.
      track: Color.alphaBlend(
          bar.withValues(alpha: dark ? 0.25 : 0.18), scheme.surfaceContainerLow),
      grid: scheme.outlineVariant.withValues(alpha: 0.6),
      axis: scheme.outlineVariant,
      goal: scheme.onSurfaceVariant,
      inkPrimary: scheme.onSurface,
      inkSecondary: scheme.onSurfaceVariant,
      tooltip: scheme.inverseSurface,
      onTooltip: scheme.onInverseSurface,
    );
  }
}
