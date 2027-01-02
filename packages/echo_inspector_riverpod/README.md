# ECHO Inspector for Riverpod

See which providers changed or failed next to the API calls behind them.

## Install

```sh
flutter pub add echo_network_inspector echo_inspector_riverpod flutter_riverpod
```

Requires Riverpod 3, Dart 3.7, and Flutter 3.29 or newer.

## Quick start

```dart
import 'package:echo_inspector_riverpod/echo_inspector_riverpod.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final inspector = EchoInspector();

Widget withEcho(Widget app) => ProviderScope(
  observers: [EchoProviderObserver(inspector)],
  child: app,
);
```

Call `runApp(withEcho(const MyApp()))`. Type `tag:riverpod` in the ECHO search box to see only these logs. Give a provider a `name` to make its logs easier to read.

| Setting | Default | What it does |
| --- | --- | --- |
| `includeValues` | `false` | Adds the text of each new value, not only its type |
| `logLifecycle` | `false` | Also logs when a provider is created and disposed |

`includeValues` uses `toString`, and ECHO cannot recognize every private value in that text. Leave it off where providers hold personal data.

On Riverpod 2, write a small `ProviderObserver` that calls `inspector.log(message, tag: 'Riverpod')`.

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for search, sharing, and the other integrations.
