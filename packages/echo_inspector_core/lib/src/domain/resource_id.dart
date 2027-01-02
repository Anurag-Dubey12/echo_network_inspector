final _resourceId = RegExp(
  r'^(?:\d+|[0-9a-f]{24}|[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})$',
  caseSensitive: false,
);

/// Whether a path segment looks like a record ID.
bool isResourceId(String segment) => _resourceId.hasMatch(segment);
