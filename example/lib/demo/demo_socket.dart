import 'dart:async';
import 'dart:convert';
import 'dart:io';

final _eventName = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$');

/// Sends an unsolicited event, then acknowledges named events on one socket.
Future<void> handleDemoSocket(HttpRequest request) async {
  final socket = await WebSocketTransformer.upgrade(request);
  try {
    socket.add(jsonEncode({'event': 'server.ready'}));
    await for (final message in socket.timeout(const Duration(seconds: 20))) {
      final event = _decodeEvent(message);
      if (event == null) {
        socket.add(jsonEncode({'event': 'server.invalid_event'}));
        continue;
      }
      socket.add(
        jsonEncode({
          'id': event.id,
          'event': 'server.${event.name}',
          'data': {
            'received': true,
            if (event.text case final text?)
              'text': 'Store support received: $text',
          },
        }),
      );
    }
  } on TimeoutException {
    // Bound the lifetime of idle demo connections.
  } on WebSocketException {
    // The page can leave while replies are in flight.
  } finally {
    await socket.close(WebSocketStatus.normalClosure);
  }
}

({int id, String name, String? text})? _decodeEvent(Object? message) {
  if (message is! String || message.length > 2048) return null;
  try {
    final data = jsonDecode(message);
    if (data
        case {
          'id': final num id,
          'event': final String name,
        }
        when id >= 0 &&
            id <= 0x7fffffff &&
            id == id.toInt() &&
            _eventName.hasMatch(name)) {
      final text = switch (data) {
        {'data': {'text': final String value}}
            when name.startsWith('chat.message.') && value.length <= 200 =>
          value,
        _ => null,
      };
      return (id: id.toInt(), name: name, text: text);
    }
  } on FormatException {
    return null;
  }
  return null;
}
