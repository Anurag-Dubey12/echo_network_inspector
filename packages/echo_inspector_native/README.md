# ECHO Inspector Native

Capture HTTP calls from Android OkHttp clients and iOS URLSession data tasks your app configures. Install this optional adapter alongside your inspector. It is a separate Flutter plugin for Dart 3.3 and Flutter 3.19 or newer. Android builds use Java 17 and compile against Android API 34 or newer.

```sh
flutter pub add echo_inspector_core echo_inspector_native
```

## Connect the Flutter inspector

```dart
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_native/echo_inspector_native.dart';

final inspector = EchoNetworkInspector();
final nativeCapture = EchoNativeCapture(inspector)..start();
```

Attach a viewer to the same inspector and search `source:native`. Use one active native bridge per app, start it before running instrumented native calls, and await `nativeCapture.stop()` before disposing the inspector. When ECHO capture is disabled, the bridge does not subscribe.

## Headers and bodies

Only metadata is captured by default. To see headers and text bodies as well:

```dart
final nativeCapture = EchoNativeCapture(inspector, captureBodies: true)..start();
```

ECHO masks sensitive fields before it stores them. JSON, XML, form, and text bodies are copied in full. Set `maxPayloadBytes` on the inspector to leave out larger ones. Binary and one-time bodies and event streams are left out. Copying needs free phone memory, so set a limit if your app handles very large responses. Plain text also needs `capturePlainText: true`. On Android, OkHttp then returns a text response only after all of it has arrived, so leave this off for responses that stay open.

## Android

Install the interceptor on the OkHttp client you own, or supply that client to an SDK that accepts one.

```kotlin
import dev.echo.inspector.nativecapture.EchoOkHttpInterceptor
import okhttp3.OkHttpClient

val client = OkHttpClient.Builder()
    .addInterceptor(EchoOkHttpInterceptor())
    .build()
```

The recorded duration ends when OkHttp returns response headers. Body sizes are taken from declared lengths when available. ECHO leaves the response stream to the caller.

## iOS

Use the helper to create and start a request on your existing URLSession. It returns the task for cancellation.

```swift
import echo_inspector_native

let task = EchoURLSession.startDataTask(in: session, with: request) { data, response, error in
    // Handle the original URLSession result.
}
```

The recorded duration runs until the task completes. Client configuration, authentication, and completion behavior stay with your session.

The bridge sends method, endpoint, status, timing, and available byte counts. Query strings, URL credentials, and fragments always stay off the channel. Headers and bodies do too, unless you turn on `captureBodies`. Keep secrets out of URL paths. Capture applies to clients you wire up, including SDKs that accept one of those clients. SDKs with their own inaccessible networking stack and Apple background sessions are outside the adapter's coverage.
