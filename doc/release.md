# Release ECHO Inspector

The repository uses a Dart pub workspace. Public ECHO packages declare
hosted version constraints. Pub resolves those packages locally when
working inside this checkout.

## Verify the checkout

Run with the installed Flutter SDK from the repository root.

```sh
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
```

Run `flutter test --no-pub` in `packages/echo_inspector_ui/` and in
`example/`. Smoke-test the example on Android and iOS, including the sample’s
native share sheet and file picker. Use the bundled Android WebView fixture to check redaction and console capture. For iOS, wire the WebView controller example into a test app.

## Release order

1. `packages/echo_inspector_core/`
2. `packages/echo_inspector_ui/`, `packages/echo_inspector_dio/`,
   `packages/echo_inspector_http/`, `packages/echo_inspector_websocket/`,
   and `packages/echo_inspector_webview/` in any order
3. The root `echo_network_inspector` package

Set the public repository and issue tracker URLs in the publishable
manifests when the source repository is available. Commit the release
files and run `flutter pub publish --dry-run` from each package directory.
Check the archive and all warnings. Hosted availability checks can only
pass for unpublished internal dependencies after their versions are live.
After publishing, install both the umbrella package and a selected adapter
in fresh Flutter projects outside this workspace to verify hosted resolution.
