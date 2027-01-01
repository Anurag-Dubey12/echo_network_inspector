import 'dart:convert';

/// Text a person can edit, or null for streams, forms, and binary data.
String? editableText(Object? data) {
  if (data == null) return '';
  if (data is String) return data;
  if (data is List<int>) {
    return null;
  }
  if (data is! Map && data is! List) return null;
  try {
    return const JsonEncoder.withIndent('  ').convert(data);
  } on JsonUnsupportedObjectError {
    return null;
  }
}

/// Invalid JSON goes through as text, which is a useful test in itself.
Object? decodeEdited(String body) {
  if (body.trim().isEmpty) return null;
  try {
    return jsonDecode(body);
  } on FormatException {
    return body;
  }
}
