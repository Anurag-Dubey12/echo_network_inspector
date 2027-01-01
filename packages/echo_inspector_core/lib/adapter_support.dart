/// Shared HTTP classification and SSE framing for the optional adapters.
library;

export 'src/infrastructure/background.dart' show runOnEvents;
export 'src/infrastructure/http/http_capture_metadata.dart';
export 'src/infrastructure/http/sse_decoder.dart' show SseDecoder;
export 'src/infrastructure/http/response_stream.dart'
    show observeResponseCancellation;
