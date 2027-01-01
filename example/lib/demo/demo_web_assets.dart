const _assetPaths = {
  '/': 'assets/network_lab/index.html',
  '/account_demo.js': 'assets/network_lab/account_demo.js',
  '/socket_demo.js': 'assets/network_lab/socket_demo.js',
  '/web_checks.js': 'assets/network_lab/web_checks.js',
};

/// Loads the same page for the bundled WebView and the standalone local server.
Future<Map<String, String>> loadDemoWebAssets(
  Future<String> Function(String path) read,
) async =>
    {
      for (final entry in _assetPaths.entries)
        entry.key: await read(entry.value),
    };
