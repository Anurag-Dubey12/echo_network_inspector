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

Open the viewer with a context below your app’s navigator. Mount `EchoInspectorOverlay` in `MaterialApp.builder` to keep the retained HTTP call count available across routes. The viewer can share text and JSON captures and open a saved ECHO JSON file. For macOS file access, see the [file selector setup](https://pub.dev/packages/file_selector#setup).

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for more integrations and the sample app.
