import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';

import 'firestore_data.dart';

/// Runs Cloud Firestore operations and records them in ECHO.
///
/// Firestore uses its own native networking, so ECHO cannot observe it from
/// outside. Call these methods in place of the ones on the reference. Results
/// and errors are the same.
final class InspectorFirestore {
  const InspectorFirestore(this.inspector);

  final EchoNetworkInspector inspector;

  Future<DocumentSnapshot<T>> getDocument<T>(
    DocumentReference<T> document, [
    GetOptions? options,
  ]) =>
      _track('GET', document.path, () => document.get(options),
          describe: documentData);

  /// Reads a query or a collection.
  ///
  /// Firestore hides the path of a filtered query, so [name] labels it.
  Future<QuerySnapshot<T>> getQuery<T>(
    Query<T> query, {
    GetOptions? options,
    String? name,
  }) =>
      _track('QUERY', name ?? queryPath(query), () => query.get(options),
          describe: queryData);

  Future<DocumentReference<T>> add<T>(
    CollectionReference<T> collection,
    T data,
  ) =>
      _track('ADD', collection.path, () => collection.add(data),
          request: data, describe: (document) => {'path': document.path});

  Future<void> set<T>(
    DocumentReference<T> document,
    T data, [
    SetOptions? options,
  ]) =>
      _track('SET', document.path, () => document.set(data, options),
          request: data);

  Future<void> update<T>(
    DocumentReference<T> document,
    Map<Object, Object?> data,
  ) =>
      _track('UPDATE', document.path, () => document.update(data),
          request: data);

  Future<void> delete<T>(DocumentReference<T> document) =>
      _track('DELETE', document.path, document.delete);

  Stream<DocumentSnapshot<T>> documentSnapshots<T>(
    DocumentReference<T> document, {
    bool includeMetadataChanges = false,
  }) =>
      _listen(
        document.path,
        document.snapshots(includeMetadataChanges: includeMetadataChanges),
        documentData,
      );

  Stream<QuerySnapshot<T>> querySnapshots<T>(
    Query<T> query, {
    bool includeMetadataChanges = false,
    String? name,
  }) =>
      _listen(
        name ?? queryPath(query),
        query.snapshots(includeMetadataChanges: includeMetadataChanges),
        queryData,
      );

  Future<R> _track<R>(
    String operation,
    String path,
    Future<R> Function() action, {
    Object? request,
    Object? Function(R result)? describe,
  }) =>
      inspector.track(
        '$operation $path',
        action,
        protocol: NetworkProtocol.firestore,
        request: firestoreValue(request),
        describe: describe,
      );

  Stream<S> _listen<S>(
    String path,
    Stream<S> snapshots,
    Object? Function(S snapshot) describe,
  ) {
    if (!inspector.isCapturing) return snapshots;
    final call = inspector.recorder(
      protocol: NetworkProtocol.firestore,
      label: 'LISTEN $path',
    );
    return snapshots.transform(
      StreamTransformer.fromHandlers(
        handleData: (snapshot, sink) {
          call.record(NetworkPhase.received, payload: describe(snapshot));
          sink.add(snapshot);
        },
        handleError: (error, stack, sink) {
          call.record(
            NetworkPhase.error,
            details: error is FirebaseException
                ? error.code
                : error.runtimeType.toString(),
          );
          sink.addError(error, stack);
        },
      ),
    );
  }
}
