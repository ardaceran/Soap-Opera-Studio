import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// "Velvet set": the deep green velvet of an old telenovela studio, blush and
// champagne for the lights. Series titles are set in Bodoni Moda italic like a
// magazine cover; everything you read or tap is Archivo.

const Color kVelvet = Color(0xFF0C3B35); // page background
const Color kVelvetDeep = Color(0xFF082A26); // bars, sheets
const Color kVelvetLift = Color(0xFF14493F); // cards, fields
const Color kBlush = Color(0xFFF3B6C4); // the one action colour
const Color kChampagne = Color(0xFFE5CF9E); // countdowns, rules, highlights
const Color kIvory = Color(0xFFF7EFE4); // text
const Color kSage = Color(0xFFA4C2B9); // quiet text
const Color kSageDim = Color(0xFF6F8F86); // hints, disabled
const Color kAlert = Color(0xFFFF8A80); // errors

// Older names used across the screens, mapped onto the new palette.
const Color kGold = kChampagne;
const Color kBg = kVelvet;
const Color kCard = kVelvetLift;
const Color kGreen = Color(0xFF9FD8B9);
const Color kBlue = kChampagne;
const Color kGrey = kSageDim;
const Color kMuted = kSage;

/// Magazine-cover type for series titles and big moments.
TextStyle display(double size,
    {bool italic = true, Color color = kIvory, FontWeight weight = FontWeight.w500}) {
  return GoogleFonts.getFont('Bodoni Moda',
      fontSize: size,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      fontWeight: weight,
      color: color,
      height: 1.02,
      letterSpacing: -0.5);
}

ThemeData buildTheme() {
  final base = ThemeData(useMaterial3: true, brightness: Brightness.dark);
  final ui = GoogleFonts.getTextTheme('Archivo', base.textTheme)
      .apply(bodyColor: kIvory, displayColor: kIvory);
  final text = ui.copyWith(
    headlineLarge: display(34),
    headlineMedium: display(28),
    headlineSmall: display(24),
    titleLarge: ui.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
    titleMedium: ui.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    bodyMedium: ui.bodyMedium?.copyWith(height: 1.45),
    labelLarge: ui.labelLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.1),
  );
  const scheme = ColorScheme.dark(
    primary: kBlush,
    onPrimary: kVelvetDeep,
    secondary: kChampagne,
    onSecondary: kVelvetDeep,
    surface: kVelvet,
    onSurface: kIvory,
    surfaceContainerHighest: kVelvetLift,
    surfaceContainerHigh: kVelvetLift,
    surfaceContainer: kVelvetLift,
    surfaceContainerLow: kVelvetDeep,
    onSurfaceVariant: kSage,
    outline: kSageDim,
    outlineVariant: Color(0xFF2A5E54),
    error: kAlert,
  );
  final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(40));
  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: kVelvet,
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: kVelvet,
      foregroundColor: kIvory,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: display(26),
    ),
    cardTheme: CardThemeData(
      color: kVelvetLift,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kBlush,
        foregroundColor: kVelvetDeep,
        disabledBackgroundColor: kVelvetLift,
        disabledForegroundColor: kSageDim,
        shape: pill,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        textStyle: text.labelLarge?.copyWith(fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kIvory,
        side: const BorderSide(color: kChampagne, width: 1),
        shape: pill,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        textStyle: text.labelLarge?.copyWith(fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: kChampagne,
        textStyle: text.labelLarge,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: kVelvetLift,
      labelStyle: const TextStyle(color: kSage),
      hintStyle: const TextStyle(color: kSageDim),
      prefixIconColor: kSage,
      suffixIconColor: kSage,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: kChampagne, width: 1.2)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: kVelvetDeep,
      indicatorColor: kBlush,
      height: 70,
      surfaceTintColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? kVelvetDeep : kSage)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => text.labelMedium?.copyWith(
          color: s.contains(WidgetState.selected) ? kIvory : kSage,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: kVelvetDeep,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: kSageDim,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: kVelvetDeep,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: display(24),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: kChampagne,
      contentTextStyle: text.bodyMedium?.copyWith(color: kVelvetDeep),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: kVelvetLift,
      selectedColor: kBlush,
      labelStyle: text.labelLarge?.copyWith(color: kIvory),
      secondaryLabelStyle: text.labelLarge?.copyWith(color: kVelvetDeep),
      side: BorderSide.none,
      shape: pill,
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? kBlush : Colors.transparent),
      checkColor: const WidgetStatePropertyAll(kVelvetDeep),
      side: const BorderSide(color: kSage, width: 1.5),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: kBlush,
      linearTrackColor: kVelvetLift,
    ),
    dividerTheme: const DividerThemeData(color: Color(0xFF2A5E54), thickness: 1),
    listTileTheme: const ListTileThemeData(iconColor: kSage),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: kBlush,
      foregroundColor: kVelvetDeep,
      shape: StadiumBorder(),
    ),
  );
}

String usd(int cents) => '\$${(cents / 100).toStringAsFixed(2)}';
