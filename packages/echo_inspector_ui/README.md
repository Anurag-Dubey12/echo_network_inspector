# ECHO Inspector UI

Browse captured traffic in a dark, in-app Flutter inspector with search, details, comparison, a waterfall, and statistics.

## Install

```sh
flutter pub add echo_inspector_core echo_inspector_ui
```

Requires Dart 3.12 and Flutter 3.44 or newer.

## Quick start

```dart
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_ui/echo_inspector_ui.dart';
import 'package:flutter/material.dart';

Future<void> openInspector(
  BuildContext context,
  EchoNetworkInspector inspector,
) =>
    showEchoNetworkInspector(context, inspector);
```

Open the viewer from a context below the app's navigator, or embed `EchoNetworkInspectorView(inspector: inspector)` in your own route.

## Keep a floating launcher

Pass the app's navigator key and use the same inspector your adapters record into.

```dart
final navigatorKey = GlobalKey<NavigatorState>();

Widget buildApp(EchoNetworkInspector inspector, Widget home) => MaterialApp(
  navigatorKey: navigatorKey,
  builder: (_, child) => EchoInspectorOverlay(
    inspector: inspector,
    navigatorKey: navigatorKey,
    child: child!,
  ),
  home: home,
);
```

The counter shows unfiltered retained traffic. Press and hold it to reveal circular shortcuts for **Statistics** and **Clear traffic**. Tap **×** to collapse them. Use `showWhenEmpty: false` to display it after the first capture. Use **Share capture** for text or JSON, and **Open capture** to review saved ECHO JSON. For macOS file access, see the [file selector setup](https://pub.dev/packages/file_selector#setup).

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for more integrations and the sample app.
