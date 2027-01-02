/// Identifies the wire protocol or application-level operation.
enum NetworkProtocol {
  http('HTTP'),
  webSocket('WebSocket'),
  webView('WebView'),
  graphQl('GraphQL'),
  serverSentEvents('SSE'),
  grpc('gRPC'),
  grpcWeb('gRPC-Web'),
  mqtt('MQTT'),
  firestore('Firestore'),
  webhook('Webhook'),
  tcp('TCP'),
  udp('UDP'),
  custom('Custom');

  const NetworkProtocol(this.displayName);

  final String displayName;
}
