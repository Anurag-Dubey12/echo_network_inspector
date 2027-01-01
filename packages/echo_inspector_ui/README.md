# ECHO Inspector UI

Browse captured traffic in an in-app Flutter inspector with search, details, comparison, a problem finder, a waterfall, and statistics. Mock, pause, and replay calls from the same screens, or view traffic in the **echo_inspector_ui** tab of Flutter DevTools.

## Install

```sh
flutter pub add echo_inspector_core echo_inspector_ui
```

Requires Dart 3.3 and Flutter 3.19 or newer.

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

## Inspect and share a flow

Create a named trace with the core inspector and run your requests inside `runInTrace`. Search `flow:checkout`, open a matching entry, and select **View this flow** to select one run. **Share this flow (.json)** exports that run for reopening through **Open capture**. [Dio flow setup](https://pub.dev/packages/echo_network_inspector#capture-and-share-a-flow)

## Compare flows

Open a flow and choose **Compare flows**. Pick another live run or open a saved ECHO JSON capture. The comparison highlights added, removed, failed, and slower HTTP requests and shows status and duration on each side. Tap a matched request for its details. [Flow comparison walkthrough](https://pub.dev/packages/echo_network_inspector#compare-two-flows)

## Test and simulate

Open **Simulate** to mock responses, choose an offline, slow, or unstable network, use a saved capture as a server, and pause calls for editing. These tools work with the Dio and `package:http` adapters, and with every Dart call seen by `captureAllHttp`. [Testing guide](https://pub.dev/packages/echo_network_inspector#test-without-changing-the-server)

## Choose a theme

ECHO is dark by default. Use `EchoInspector(themeMode: ThemeMode.light)` or `ThemeMode.system`, or change `echoInspectorThemeMode.value` at any time.

## Sensitive values and copy reports

Set `EchoInspector(showSensitiveValues: false)` to mask sensitive headers and body fields in live details. The default is `true`. The detail and body copy buttons use a branded ECHO report with redacted values and formatted JSON.

## Keep a floating launcher

ECHO attaches the counter when the app navigator mounts. Use the same inspector your adapters record into. Set `showOverlayBubble: false` on that inspector to hide the counter while capture continues.

```dart
final inspector = EchoInspector(showOverlayBubble: true);

Widget buildApp(Widget home) => MaterialApp(
  navigatorKey: inspector.navigatorKey,
  home: home,
);
```

Pass `navigatorKey: existingKey` to `EchoInspector` if your app already owns a key. Dispose the inspector when its owner is finished.

The counter shows unfiltered retained traffic. Press and hold it to reveal circular shortcuts for **Statistics**, **Report a bug**, and **Clear traffic**. Tap **×** to collapse them. Use `showWhenEmpty: false` to display it after the first capture. Use **Share capture** for a text report, ECHO JSON, or sanitized HTTP HAR. Choose **Open capture** from the share menu to review saved ECHO JSON. For macOS file access, see the [file selector setup](https://pub.dev/packages/file_selector#setup).

Open **Problems** to review failing, slow, large, duplicate, and possible N+1 calls, changed API responses, and login loops. Open **Login** to follow each expired token from the 401 to the next try. Tap **Pin** in a call to keep it after **Clear traffic** and add a note. **Send again** appears on eligible live calls when the app supplies a replay handler. [Replay setup](https://pub.dev/packages/echo_network_inspector#replay-an-http-request)

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for more integrations and the sample app.
