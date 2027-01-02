import '../domain/enums/network_phase.dart';
import '../domain/network_event.dart';

/// One HTTP request with its latest response and final result.
final class HttpExchange {
  HttpExchange({this.request});

  final NetworkEvent? request;

  /// The last event with a status code.
  NetworkEvent? response;

  /// The last response, error, or cancellation. Null while the call runs.
  NetworkEvent? result;

  NetworkEvent get event => request ?? result!;
  String? get url => event.url ?? response?.url ?? result?.url;
  String? get note => request?.note ?? result?.note;
  bool get mocked => event.mocked || (result?.mocked ?? false);
}

/// Pairs requests with their results in the order the calls started.
List<HttpExchange> pairHttpExchanges(Iterable<NetworkEvent> events) {
  final exchanges = <HttpExchange>[];
  final sessions = <int, HttpExchange>{};
  for (final event in events) {
    if (!event.isHttpExchange) continue;
    if (event.phase == NetworkPhase.request) {
      final exchange = HttpExchange(request: event);
      exchanges.add(exchange);
      sessions[event.session] = exchange;
      continue;
    }
    final exchange = sessions.putIfAbsent(event.session, () {
      final exchange = HttpExchange();
      exchanges.add(exchange);
      return exchange;
    });
    exchange.result = event;
    if (event.statusCode != null) exchange.response = event;
  }
  return exchanges;
}
