import 'package:flutter/material.dart';

const inspectorAccent = Color(0xff57d7c3);
const inspectorOnAccent = Color(0xff08332e);

/// The appearance of every ECHO screen in this app. Dark by default.
final echoInspectorThemeMode = ValueNotifier(ThemeMode.dark);

bool _isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

Color inspectorSurfaceLow(BuildContext context) =>
    _isDark(context) ? const Color(0xff191e20) : const Color(0xffe9efed);
Color inspectorSurfaceHigh(BuildContext context) =>
    _isDark(context) ? const Color(0xff272d2f) : const Color(0xffdfe7e4);
Color inspectorSurfaceHighest(BuildContext context) =>
    _isDark(context) ? const Color(0xff31383a) : const Color(0xffd3ddda);

// Outcome colors stay distinct from the navigation accent on both surfaces.
Color inspectorSuccess(BuildContext context) =>
    _isDark(context) ? const Color(0xff59d589) : const Color(0xff12703a);
Color inspectorFailure(BuildContext context) =>
    _isDark(context) ? const Color(0xffff7079) : const Color(0xffb3202c);

/// Applies ECHO's palette independently of the host app's theme.
class InspectorTheme extends StatelessWidget {
  const InspectorTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: echoInspectorThemeMode,
        child: child,
        builder: (context, mode, child) => Theme(
          data: inspectorTheme(
            switch (mode) {
              ThemeMode.dark => Brightness.dark,
              ThemeMode.light => Brightness.light,
              ThemeMode.system => MediaQuery.platformBrightnessOf(context),
            },
          ),
          child: child!,
        ),
      );
}

final _themes = <Brightness, ThemeData>{};

ThemeData inspectorTheme(Brightness brightness) =>
    _themes[brightness] ??= _build(brightness);

ThemeData _build(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors = ColorScheme.fromSeed(
    seedColor: inspectorAccent,
    brightness: brightness,
  );
  final background = dark ? const Color(0xff101517) : const Color(0xfff7faf9);
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: background,
    popupMenuTheme: PopupMenuThemeData(
      color: dark ? const Color(0xff272d2f) : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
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
