import 'package:flutter/material.dart';

class StoreProductImage extends StatelessWidget {
  const StoreProductImage({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => url.isEmpty
      ? const Icon(Icons.shopping_bag_outlined)
      : Image.network(
          url,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const Icon(Icons.shopping_bag_outlined),
        );
}
