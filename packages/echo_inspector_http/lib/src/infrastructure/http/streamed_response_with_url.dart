import 'package:http/http.dart' as http;

/// Preserves the final response URL while wrapping the original body stream.
class StreamedResponseWithUrl extends http.StreamedResponse
    implements http.BaseResponseWithUrl {
  StreamedResponseWithUrl(
    Stream<List<int>> stream,
    http.StreamedResponse response,
    this.url,
  ) : super(
        stream,
        response.statusCode,
        contentLength: response.contentLength,
        request: response.request,
        headers: response.headers,
        isRedirect: response.isRedirect,
        persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase,
      );

  @override
  final Uri url;
}
