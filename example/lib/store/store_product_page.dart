import 'package:flutter/material.dart';

import 'store_product.dart';
import 'store_product_image.dart';

class StoreProductPage extends StatefulWidget {
  const StoreProductPage(
      {super.key, required this.product, required this.load});

  final StoreProduct product;
  final Future<StoreProduct> Function() load;

  @override
  State<StoreProductPage> createState() => _StoreProductPageState();
}

class _StoreProductPageState extends State<StoreProductPage> {
  late final _product = widget.load();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Product')),
        body: FutureBuilder<StoreProduct>(
          future: _product,
          builder: (context, snapshot) {
            final product = snapshot.data ?? widget.product;
            return ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 84),
              children: [
                if (snapshot.connectionState != ConnectionState.done)
                  const LinearProgressIndicator(),
                SizedBox(
                    height: 220, child: StoreProductImage(url: product.image)),
                const SizedBox(height: 24),
                Text(product.title,
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text(product.priceLabel,
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
                Text(product.description),
                if (snapshot.hasError)
                  const Text('Showing the details from the catalog.'),
              ],
            );
          },
        ),
      );
}
