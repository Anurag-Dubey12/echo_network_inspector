import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_firestore/echo_inspector_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('records writes, reads, and snapshots with secrets hidden', () async {
    final inspector = EchoNetworkInspector(enabled: true);
    addTearDown(inspector.dispose);
    final echo = InspectorFirestore(inspector);
    final users = FakeFirebaseFirestore().collection('users');

    final user = await echo.add(users, {
      'name': 'Ada',
      'password': 'hunter2',
      'joined': Timestamp(0, 0),
    });
    await echo.update(user, {'name': 'Grace'});
    final snapshot = await echo.getDocument(user);
    expect(snapshot.data()!['password'], 'hunter2');
    final found = await echo.getQuery(
      users.where('name', isEqualTo: 'Grace'),
      name: 'users named Grace',
    );
    expect(found.size, 1);
    expect((await echo.documentSnapshots(user).first).exists, isTrue);
    await echo.delete(user);

    final labels = {for (final event in inspector.events) event.label};
    expect(labels, containsAll(['ADD users', 'QUERY users named Grace']));
    expect(
      inspector.events.every(
        (event) => event.protocol == NetworkProtocol.firestore,
      ),
      isTrue,
    );
    final text = inspector.events.map((event) => event.payload).join();
    expect(text, contains('1970-01-01'));
    expect(text, isNot(contains('hunter2')));
  });
}
