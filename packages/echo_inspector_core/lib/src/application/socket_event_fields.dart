import 'dart:convert';

Map<String, String> socketEventFields(Object? message) {
  if (message is String) {
    // This budget is independent of the body preview limit.
    if (message.length > 65536) return const {};
    try {
      message = jsonDecode(message);
    } on FormatException {
      return const {};
    }
  }
  if (message is! Map) return const {};
  return {
    for (final key in const ['event', 'type', 'action'])
      if (message[key] case final String value) key: value,
  };
}

final _eventIdentifier = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.:/-]*$');

String? validatedSocketEventName(String value) {
  final name = value.trim();
  return name.length <= 128 && _eventIdentifier.hasMatch(name) ? name : null;
}
