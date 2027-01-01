import 'package:dio/dio.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_dio/echo_inspector_dio.dart';

import 'store_product.dart';

/// Loads the demo catalog through the same inspector as the other app screens.
final class StoreClient {
  StoreClient(EchoNetworkInspector inspector, {Uri? fixture})
      : _dio = Dio(BaseOptions(
          baseUrl: (fixture ?? Uri.https('fakestoreapi.com')).origin,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
        )) {
    _dio.interceptors.add(InspectorDioInterceptor(inspector));
  }

  final Dio _dio;

  Future<List<StoreProduct>> loadCatalog() async {
    final response = await _dio.get<List<dynamic>>('/products');
    return response.data!
        .map((value) => StoreProduct.fromJson(value as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<StoreProduct> loadProduct(int id) async {
    final response = await _dio.get<Map<String, dynamic>>('/products/$id');
    return StoreProduct.fromJson(response.data!);
  }

  void close() => _dio.close(force: true);
}
