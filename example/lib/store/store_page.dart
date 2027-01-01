import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../demo/demo_page.dart';
import '../demo/demo_socket_feed.dart';
import '../demo/socket_demo_page.dart';
import '../webview_demo.dart';
import 'store_client.dart';
import 'store_product.dart';
import 'store_product_page.dart';
import 'store_product_image.dart';

class StorePage extends StatefulWidget {
  const StorePage({
    super.key,
    required this.inspector,
    required this.socketFeed,
    this.fixture,
  });

  final EchoNetworkInspector inspector;
  final DemoSocketFeed socketFeed;
  final Uri? fixture;

  @override
  State<StorePage> createState() => _StorePageState();
}

class _StorePageState extends State<StorePage> {
  late final _client = StoreClient(widget.inspector, fixture: widget.fixture);
  late Future<List<StoreProduct>> _catalog = _client.loadCatalog();
  String? _category;

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  void _reload() => setState(() {
        _category = null;
        _catalog = _client.loadCatalog();
      });

  void _open(Widget page) {
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  void _openWebView() {
    const supported = {
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.macOS,
    };
    if (kIsWeb || !supported.contains(defaultTargetPlatform)) {
      _open(Scaffold(
        appBar: AppBar(title: const Text('WebView')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
                'Open the Android, iOS, or macOS app to inspect the embedded account page.',
                textAlign: TextAlign.center),
          ),
        ),
      ));
      return;
    }
    _open(WebViewDemo(
      fixture: widget.fixture,
      inspector: widget.inspector,
      trace: widget.inspector.createTrace('Store account'),
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('ECHO Store'),
          actions: [
            IconButton(
              tooltip: 'Socket',
              icon: const Icon(Icons.chat_bubble_outline),
              onPressed: () {
                widget.socketFeed.start();
                _open(SocketDemoPage(feed: widget.socketFeed));
              },
            ),
            IconButton(
              tooltip: 'WebView',
              icon: const Icon(Icons.web_outlined),
              onPressed: _openWebView,
            ),
            PopupMenuButton<String>(
              onSelected: (_) => _open(DemoPage(
                inspector: widget.inspector,
                fixture: widget.fixture,
                socketFeed: widget.socketFeed,
              )),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'network', child: Text('Network checks')),
              ],
            ),
          ],
        ),
        body: FutureBuilder<List<StoreProduct>>(
          future: _catalog,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Could not load products.'),
                    const SizedBox(height: 12),
                    FilledButton(
                        onPressed: _reload, child: const Text('Retry')),
                  ],
                ),
              );
            }
            final products = snapshot.requireData;
            final categories =
                products.map((product) => product.category).toSet();
            final visible = products
                .where((product) =>
                    _category == null || product.category == _category)
                .toList();
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 84),
              itemCount: visible.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: _category,
                      hint: const Text('All categories'),
                      onChanged: (category) =>
                          setState(() => _category = category),
                      items: [
                        const DropdownMenuItem(
                            value: null, child: Text('All categories')),
                        for (final category in categories)
                          DropdownMenuItem(
                              value: category, child: Text(category)),
                      ],
                    ),
                  );
                }
                final product = visible[index - 1];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  leading: SizedBox(
                      width: 60,
                      height: 60,
                      child: StoreProductImage(url: product.image)),
                  title: Text(product.title,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(product.category),
                  trailing: Text(product.priceLabel),
                  onTap: () => _open(StoreProductPage(
                      product: product,
                      load: () => _client.loadProduct(product.id))),
                );
              },
            );
          },
        ),
      );
}
