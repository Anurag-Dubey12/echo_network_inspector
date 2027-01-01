/// Shared HTTP classification and SSE framing for the optional adapters.
library;

export 'src/application/background.dart' show runOnEvents;
export 'src/application/http_call_claims.dart'
    show HttpCallClaim, HttpCallClaims, httpCallClaims;
export 'src/application/http_capture_metadata.dart';
export 'src/application/http_exchange.dart';
export 'src/domain/resource_id.dart';
export 'src/infrastructure/http/sse_decoder.dart' show SseDecoder;
export 'src/infrastructure/http/response_stream.dart'
    show observeResponseCancellation;
