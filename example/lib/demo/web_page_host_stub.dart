Future<({Uri uri, Future<void> Function() close})> startDemoWebPage() =>
    Future.error(
      UnsupportedError('The embedded demo requires a native WebView.'),
    );
