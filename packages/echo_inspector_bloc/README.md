# ECHO Inspector for BLoC

See what your blocs and cubits did next to the API calls they made, such as *event → call → new state*.

## Install

```sh
flutter pub add echo_network_inspector echo_inspector_bloc bloc
```

Requires Dart 3.3 and Flutter 3.19 or newer. Works with `bloc` 8.1.2 through 9.

## Quick start

```dart
import 'package:bloc/bloc.dart';
import 'package:echo_inspector_bloc/echo_inspector_bloc.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';

final inspector = EchoInspector();

void setUpBloc() => Bloc.observer = EchoBlocObserver(inspector);
```

Call `setUpBloc()` in `main`, before `runApp`. Type `tag:bloc` in the ECHO search box to see only these logs.

| Setting | Default | What it does |
| --- | --- | --- |
| `includeValues` | `false` | Adds the text of each event and state, not only its type |
| `logLifecycle` | `false` | Also logs when a bloc is created and closed |

`includeValues` uses `toString`, and ECHO cannot recognize every private value in that text. Leave it off where states hold personal data.

`Bloc.observer` holds one observer. If you already have your own, extend `EchoBlocObserver` instead of `BlocObserver`, or use `MultiBlocObserver` from `bloc` 9.

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for search, sharing, and the other integrations.
