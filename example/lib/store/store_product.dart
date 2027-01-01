final class StoreProduct {
  const StoreProduct({
    required this.id,
    required this.title,
    required this.price,
    required this.category,
    required this.description,
    required this.image,
  });

  factory StoreProduct.fromJson(Map<String, dynamic> json) => StoreProduct(
        id: json['id'] as int,
        title: json['title'] as String,
        price: (json['price'] as num).toDouble(),
        category: json['category'] as String,
        description: json['description'] as String,
        image: json['image'] as String,
      );

  final int id;
  final String title;
  final double price;
  final String category;
  final String description;
  final String image;

  String get priceLabel => '\$${price.toStringAsFixed(2)}';
}
