import 'package:dio/dio.dart';
import 'package:echo_inspector_core/adapter_support.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';

/// The protocol and recordable body of a Dio request.
(NetworkProtocol?, Object?) dioRequestCapture(
  RequestOptions options,
  Uri uri,
  int limit,
) {
  final data = options.data;
  final protocol = httpRequestProtocol(uri, data, options.contentType, limit);
  if (data is! FormData) {
    return (protocol, httpRequestPreview(data, protocol, limit));
  }

  final fields = <String, List<String>>{};
  for (final field in data.fields) {
    fields.putIfAbsent(field.key, () => []).add(field.value);
  }
  final operations = fields['operations'];
  if (operations != null &&
      (fields.containsKey('map') ||
          operations.any(
            (value) =>
                httpRequestProtocol(uri, value, options.contentType, limit) ==
                NetworkProtocol.graphQl,
          ))) {
    // Parse the operations envelope separately from the untouched FormData.
    // Ambiguous or malformed operation fields never enter the preview.
    return (
      NetworkProtocol.graphQl,
      operations.length == 1
          ? httpRequestPreview(
              operations.single,
              NetworkProtocol.graphQl,
              limit,
            )
          : null,
    );
  }
  return (
    protocol,
    httpRequestPreview(
      {'fields': fields, 'fileCount': data.files.length},
      protocol,
      limit,
    ),
  );
}
