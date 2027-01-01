import 'package:cloud_firestore/cloud_firestore.dart';

/// A large result needs enough rows to recognize it, not all of them.
const _maxDocuments = 50;

Object? documentData(DocumentSnapshot<Object?> document) => {
      'path': document.reference.path,
      'exists': document.exists,
      'fromCache': document.metadata.isFromCache,
      if (document.exists) 'data': firestoreValue(document.data()),
    };

Object? queryData(QuerySnapshot<Object?> result) => {
      'count': result.size,
      'fromCache': result.metadata.isFromCache,
      'documents': [
        for (final document in result.docs.take(_maxDocuments))
          {
            'path': document.reference.path,
            'data': firestoreValue(document.data()),
          },
      ],
      if (result.size > _maxDocuments) 'omitted': result.size - _maxDocuments,
    };

/// The collection path. A query does not expose its collection publicly.
String queryPath(Query<Object?> query) =>
    query is CollectionReference<Object?> ? query.path : '(query)';

/// Converts Firestore types into JSON data, so secrets are hidden by key.
///
/// Converter types have no general JSON form and are left out.
Object? firestoreValue(Object? value) => switch (value) {
      null || bool() || num() || String() => value,
      final Timestamp time => time.toDate().toUtc().toIso8601String(),
      final DateTime time => time.toUtc().toIso8601String(),
      final GeoPoint point => {
          'latitude': point.latitude,
          'longitude': point.longitude,
        },
      final DocumentReference<Object?> document => document.path,
      final Blob blob => '${blob.bytes.length} bytes',
      final Map<Object?, Object?> map => {
          for (final field in map.entries)
            '${field.key}': firestoreValue(field.value),
        },
      final Iterable<Object?> list => [
          for (final item in list) firestoreValue(item)
        ],
      _ => '(${value.runtimeType})',
    };
