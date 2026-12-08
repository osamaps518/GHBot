import 'package:flutter/material.dart';

/// The app's look: option D4, charcoal and tangerine (decision 16).
/// Screens read colors and text styles from the theme, never hardcode them.
final ThemeData lightTheme = _theme(
  ColorScheme.fromSeed(
    seedColor: _tangerine,
    brightness: Brightness.light,
  ).copyWith(
    primary: _charcoal,
    onPrimary: Colors.white,
    surface: const Color(0xFFF5F5F3),
    onSurface: _charcoal,
    onSurfaceVariant: const Color(0xFF55555B),
    surfaceContainer: Colors.white,
    surfaceContainerHighest: const Color(0xFFE6E6E3),
    outline: const Color(0xFF929298),
    error: const Color(0xFFB3261E),
    onError: Colors.white,
    errorContainer: const Color(0xFFFBEAE9),
    onErrorContainer: _charcoal,
    inverseSurface: _charcoal,
    onInverseSurface: Colors.white,
    inversePrimary: const Color(0xFFFF9A4D),
  ),
  const TargetsColors(
    heroBackground: _tangerine,
    onHero: _charcoal,
    heroNumber: _charcoal,
    protein: _charcoal,
    carbs: _tangerine,
    fat: Color(0xFFB8B8BC),
  ),
);

final ThemeData darkTheme = _theme(
  ColorScheme.fromSeed(
    seedColor: _tangerine,
    brightness: Brightness.dark,
  ).copyWith(
    primary: _darkOrange,
    onPrimary: _charcoal,
    surface: const Color(0xFF111113),
    onSurface: _offWhite,
    onSurfaceVariant: const Color(0xFFA8A8AE),
    surfaceContainer: _darkCard,
    surfaceContainerHighest: const Color(0xFF2A2A2F),
    outline: const Color(0xFF5E5E66),
    error: const Color(0xFFFFB4AB),
    onError: _charcoal,
    errorContainer: const Color(0xFF3A1D22),
    onErrorContainer: _offWhite,
    inverseSurface: _offWhite,
    onInverseSurface: _charcoal,
    inversePrimary: const Color(0xFFA34200),
  ),
  const TargetsColors(
    heroBackground: _darkCard,
    onHero: _offWhite,
    heroNumber: _darkOrange,
    protein: _offWhite,
    carbs: _darkOrange,
    fat: Color(0xFF6E6E76),
  ),
);

const _charcoal = Color(0xFF1C1C1E);
const _tangerine = Color(0xFFFF7A1A);

/// Dark mode's orange, deeper than tangerine (#51).
const _darkOrange = Color(0xFFD9661A);
const _offWhite = Color(0xFFF2F2F0);
const _darkCard = Color(0xFF1D1D20);

/// What is drawn on and behind the camera on the scanner screen: the frame
/// and text in white, the scan line in tangerine and the preview in black,
/// in light and dark. The camera image is dark in both, so none follows the
/// theme (#51).
const scannerInk = Colors.white;
const scannerBackground = Colors.black;
const scannerLine = _tangerine;

/// The emphasized value in a targets explanation row.
TextStyle targetsRowValueStyle(ThemeData theme) =>
    theme.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600);

/// The round − and + buttons beside the grams field.
ButtonStyle stepButtonStyle(ThemeData theme) => IconButton.styleFrom(
  fixedSize: const Size(54, 54),
  backgroundColor: theme.colorScheme.surfaceContainerHighest,
  foregroundColor: theme.colorScheme.onSurface,
);

/// The round arrows beside the diary's day, on the card color. A disabled
/// one has no background and fades.
ButtonStyle dayArrowStyle(ThemeData theme) => IconButton.styleFrom(
  fixedSize: const Size(44, 44),
  backgroundColor: theme.colorScheme.surfaceContainer,
  foregroundColor: theme.colorScheme.onSurface,
  disabledBackgroundColor: Colors.transparent,
  disabledForegroundColor: theme.colorScheme.outline.withValues(alpha: 0.5),
);

/// Back to today on a past day: a pill on the track color.
ButtonStyle backToTodayStyle(ThemeData theme) => TextButton.styleFrom(
  backgroundColor: theme.colorScheme.surfaceContainerHighest,
  foregroundColor: theme.colorScheme.onSurface,
  minimumSize: const Size(0, 40),
  padding: const EdgeInsets.symmetric(horizontal: 16),
);

/// The entry screen's day: a field-shaped button like the grams field, its
/// text at the start.
ButtonStyle dayFieldStyle(ThemeData theme) => OutlinedButton.styleFrom(
  backgroundColor: theme.colorScheme.surfaceContainer,
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  padding: const EdgeInsets.symmetric(horizontal: 14),
  alignment: AlignmentDirectional.centerStart,
  textStyle: theme.textTheme.bodyLarge,
);

/// A text button on the daily calories card: Edit targets, in the card's
/// text color.
ButtonStyle heroLinkStyle(TargetsColors colors) => TextButton.styleFrom(
  foregroundColor: colors.onHero,
  minimumSize: const Size(0, 44),
  padding: const EdgeInsets.symmetric(horizontal: 8),
);

/// A text button that deletes: Delete on the entry screen and in its
/// confirmation, in the error color.
ButtonStyle deleteButtonStyle(ThemeData theme) =>
    TextButton.styleFrom(foregroundColor: theme.colorScheme.error);

/// Builds a theme from [colors] and the [targets] colors.
///
/// - Text fields and dropdowns share one look. `DropdownMenu` doesn't read the
///   app-wide `inputDecorationTheme`, so it gets this too.
/// - Field errors get two lines: height and weight sit side by side.
/// - A button's `textStyle` replaces the default one instead of merging with
///   it, so button text starts from the text theme to keep the Rubik font.
/// - `displayLarge` is the daily calories number on the targets screen.
/// - Text buttons (Add food, Targets, Cancel) take the text color, not the
///   orange, in dark mode too.
/// - List tiles (foods, diary entries and the move sheet's days) line up
///   with their cards' padding. The chosen one (the entry's day in
///   the move sheet) sits on the track color, in the text color.
/// - Segmented buttons are the gender and goal pickers: a pill-shaped track,
///   the chosen option filled.
/// - Progress indicators are the macro bars on the targets screen. Each bar's
///   color is its macro's.
/// - "How we calculated this" sits in a card, so expansion tiles have no
///   divider lines.
/// - App bars sit on the page color and stay flat when content scrolls
///   under them, with the title in `titleLarge` at 20 px.
/// - Choice chips are the meal picker: outlined pills, the chosen one filled
///   with a check mark. `ChoiceChip` takes its chosen colors from the
///   `secondary` chip settings.
/// - Bottom sheets (naming an extra meal) sit on the card color, with a
///   drag handle. Dialogs (deleting an entry) sit on the card color too,
///   with the title at 20 px like app bars and the body muted. So does the
///   date picker.
/// - The snackbar is the "no connection" message. Its colors already come
///   from the inverse roles in the color scheme.
ThemeData _theme(ColorScheme colors, TargetsColors targets) {
  final base = ThemeData(colorScheme: colors, fontFamily: 'Rubik');

  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: color, width: width),
  );
  final fields = InputDecorationThemeData(
    filled: true,
    fillColor: colors.surfaceContainer,
    enabledBorder: border(colors.outline, 1.5),
    focusedBorder: border(colors.primary, 2),
    errorBorder: border(colors.error, 2),
    focusedErrorBorder: border(colors.error, 2),
    errorMaxLines: 2,
  );

  const buttonSize = Size(64, 54);
  final buttonText = base.textTheme.titleMedium!.copyWith(
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );

  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      displayLarge: base.textTheme.displayLarge!.copyWith(
        fontSize: 80,
        fontWeight: FontWeight.w600,
        height: 1.05,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      headlineSmall: base.textTheme.headlineSmall!.copyWith(
        fontWeight: FontWeight.w600,
      ),
    ),
    inputDecorationTheme: fields,
    dropdownMenuTheme: DropdownMenuThemeData(inputDecorationTheme: fields),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: buttonSize,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: colors.onSurface),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: buttonSize,
        textStyle: buttonText.copyWith(fontWeight: FontWeight.w500),
        foregroundColor: colors.onSurface,
        side: BorderSide(color: colors.outline, width: 1.5),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(0, 48),
        backgroundColor: colors.surfaceContainerHighest,
        foregroundColor: colors.onSurface,
        selectedBackgroundColor: colors.primary,
        selectedForegroundColor: colors.onPrimary,
        side: BorderSide.none,
        textStyle: base.textTheme.titleSmall!.copyWith(fontSize: 15),
      ),
    ),
    cardTheme: CardThemeData(
      color: colors.surfaceContainer,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      linearMinHeight: 8,
      linearTrackColor: colors.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(999),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18),
      selectedColor: colors.onSurface,
      selectedTileColor: colors.surfaceContainerHighest,
    ),
    expansionTileTheme: const ExpansionTileThemeData(
      shape: Border(),
      collapsedShape: Border(),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: WidgetStateBorderSide.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.selected)
              ? colors.primary
              : colors.outline,
          width: 1.5,
        ),
      ),
      backgroundColor: colors.surface,
      secondarySelectedColor: colors.primary,
      checkmarkColor: colors.onPrimary,
      labelStyle: base.textTheme.bodyLarge!.copyWith(color: colors.onSurface),
      secondaryLabelStyle: base.textTheme.bodyLarge!.copyWith(
        color: colors.onPrimary,
        fontWeight: FontWeight.w500,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surfaceContainer,
      showDragHandle: true,
      dragHandleColor: colors.outline,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: colors.surfaceContainer,
      dividerColor: colors.surfaceContainerHighest,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surfaceContainer,
      titleTextStyle: base.textTheme.titleLarge!.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: colors.onSurface,
      ),
      contentTextStyle: base.textTheme.bodyLarge!.copyWith(
        fontSize: 15,
        color: colors.onSurfaceVariant,
      ),
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: colors.surface,
      scrolledUnderElevation: 0,
      titleTextStyle: base.textTheme.titleLarge!.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: colors.onSurface,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    extensions: [targets],
  );
}

/// Colors for the targets screen that Material's color scheme has no role
/// for: the daily calories card and one color per macro.
@immutable
class TargetsColors extends ThemeExtension<TargetsColors> {
  const TargetsColors({
    required this.heroBackground,
    required this.onHero,
    required this.heroNumber,
    required this.protein,
    required this.carbs,
    required this.fat,
  });

  final Color heroBackground;
  final Color onHero;
  final Color heroNumber;
  final Color protein;
  final Color carbs;
  final Color fat;

  static TargetsColors of(BuildContext context) =>
      Theme.of(context).extension<TargetsColors>()!;

  @override
  TargetsColors copyWith({
    Color? heroBackground,
    Color? onHero,
    Color? heroNumber,
    Color? protein,
    Color? carbs,
    Color? fat,
  }) => TargetsColors(
    heroBackground: heroBackground ?? this.heroBackground,
    onHero: onHero ?? this.onHero,
    heroNumber: heroNumber ?? this.heroNumber,
    protein: protein ?? this.protein,
    carbs: carbs ?? this.carbs,
    fat: fat ?? this.fat,
  );

  @override
  TargetsColors lerp(TargetsColors? other, double t) {
    if (other == null) return this;
    return TargetsColors(
      heroBackground: Color.lerp(heroBackground, other.heroBackground, t)!,
      onHero: Color.lerp(onHero, other.onHero, t)!,
      heroNumber: Color.lerp(heroNumber, other.heroNumber, t)!,
      protein: Color.lerp(protein, other.protein, t)!,
      carbs: Color.lerp(carbs, other.carbs, t)!,
      fat: Color.lerp(fat, other.fat, t)!,
    );
  }
}
