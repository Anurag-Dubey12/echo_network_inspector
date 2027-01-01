import 'package:flutter/material.dart';

const inspectorSurfaceLow = Color(0xff191e20);
const inspectorSurfaceHigh = Color(0xff272d2f);
const inspectorSurfaceHighest = Color(0xff31383a);

const inspectorAccent = Color(0xff57d7c3);
const inspectorOnAccent = Color(0xff08332e);

// Outcome colors stay distinct from the navigation accent on dark surfaces.
const inspectorSuccess = Color(0xff59d589);
const inspectorFailure = Color(0xffff7079);

/// Applies the inspector's dark palette independently of the host appearance.
ThemeData inspectorTheme() {
  final colors = ColorScheme.fromSeed(
    seedColor: inspectorAccent,
    brightness: Brightness.dark,
  );
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: const Color(0xff101517),
    popupMenuTheme: PopupMenuThemeData(
      color: inspectorSurfaceHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: const Color(0xff101517),
      foregroundColor: colors.onSurface,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        color: colors.onSurface,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
