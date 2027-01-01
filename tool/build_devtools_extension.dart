import 'dart:io';

/// Compiles the DevTools extension into the published `echo_inspector_ui` files.
///
/// Run from the repository root with a current stable Flutter on the path.
Future<void> main() async {
  const source = 'tool/devtools_extension';
  const target = 'packages/echo_inspector_ui/extension/devtools/build';
  if (!Directory(source).existsSync()) {
    stderr.writeln('Run this from the ECHO repository root.');
    exitCode = 1;
    return;
  }
  for (final arguments in [
    ['pub', 'get'],
    [
      'build',
      'web',
      '--release',
      '--no-web-resources-cdn',
      '--no-wasm-dry-run',
    ],
  ]) {
    final process = await Process.start(
      'flutter',
      arguments,
      workingDirectory: source,
      mode: ProcessStartMode.inheritStdio,
      runInShell: Platform.isWindows,
    );
    if (await process.exitCode case final code when code != 0) {
      exitCode = code;
      return;
    }
  }

  final output = Directory(target);
  if (output.existsSync()) output.deleteSync(recursive: true);
  final build = Directory('$source/build/web');
  for (final file in build.listSync(recursive: true).whereType<File>()) {
    final path =
        file.path.substring(build.path.length + 1).replaceAll(r'\', '/');
    if (!_isNeeded(path)) continue;
    final copy = File('$target/$path')..parent.createSync(recursive: true);
    file.copySync(copy.path);
  }
}

/// Keeps the one CanvasKit build that `flutter_bootstrap.js` selects. Flutter
/// also emits debug symbols, source maps, and other renderers.
bool _isNeeded(String path) =>
    !path.endsWith('.symbols') &&
    !path.endsWith('.map') &&
    path != 'flutter_service_worker.js' &&
    !path.startsWith('.') &&
    (!path.startsWith('canvaskit/') ||
        const {'canvaskit/canvaskit.js', 'canvaskit/canvaskit.wasm'}
            .contains(path));
