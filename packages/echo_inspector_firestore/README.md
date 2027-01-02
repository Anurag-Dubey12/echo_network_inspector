# ECHO Inspector for Cloud Firestore

See Cloud Firestore reads, writes, and live updates in the ECHO timeline.

## Install

```sh
flutter pub add echo_network_inspector echo_inspector_firestore cloud_firestore
```

Requires Dart 3.5 and Flutter 3.24 or newer, because Firebase does. Works with `cloud_firestore` 5.1 up to 7.

## Quick start

```dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:echo_inspector_firestore/echo_inspector_firestore.dart';
import 'package:echo_network_inspector/echo_network_inspector.dart';

final inspector = EchoInspector();
final firestore = InspectorFirestore(inspector);

Future<void> loadUser() async {
  final users = FirebaseFirestore.instance.collection('users');
  final user = await firestore.getDocument(users.doc('7'));
  await firestore.update(user.reference, {'seen': true});
}
```

Firestore does its networking in native code, so ECHO cannot watch it from outside. Call these methods in place of the ones on your reference. Results and errors are the same.

| Instead of | Use |
| --- | --- |
| `document.get()` | `getDocument(document)` |
| `query.get()` | `getQuery(query, name: 'active users')` |
| `collection.add(data)` | `add(collection, data)` |
| `document.set(data)` | `set(document, data)` |
| `document.update(data)` | `update(document, data)` |
| `document.delete()` | `delete(document)` |
| `document.snapshots()` | `documentSnapshots(document)` |
| `query.snapshots()` | `querySnapshots(query, name: 'active users')` |

Firestore hides the path of a filtered query, so give it a `name`. Query entries keep the first 50 documents. Batches and transactions are not recorded. Objects from `withConverter` show their type instead of their content.

For other Firebase SDKs, such as Storage or Functions, wrap the call with [`inspector.track`](https://pub.dev/packages/echo_network_inspector#other-sdks-and-protocols).

See the [ECHO Inspector guide](https://pub.dev/packages/echo_network_inspector) for search, sharing, and the other integrations.
