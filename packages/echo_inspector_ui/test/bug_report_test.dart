import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_ui/src/infrastructure/bug_report_capture.dart';
import 'package:echo_inspector_ui/src/presentation/enums/problem_kind.dart';
import 'package:echo_inspector_ui/src/presentation/models/bug_report.dart';
import 'package:echo_inspector_ui/src/presentation/models/inspection_entry.dart';
import 'package:echo_inspector_ui/src/presentation/models/jwt_token.dart';
import 'package:echo_inspector_ui/src/presentation/models/network_problem.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late EchoNetworkInspector inspector;
  setUp(() => inspector = EchoNetworkInspector(enabled: true));
  tearDown(() => inspector.dispose());

  void record(
    String path, {
    int status = 200,
    int ms = 20,
    int bytes = 10,
    bool mocked = false,
    Object? body,
    String method = 'GET',
  }) {
    final session = inspector.beginCaptureSession().id;
    for (final phase in [NetworkPhase.request, NetworkPhase.response]) {
      final response = phase == NetworkPhase.response;
      inspector.record(
        session: session,
        source: NetworkSource.http,
        phase: phase,
        label: method,
        uri: Uri.parse('https://api.test$path'),
        statusCode: response ? status : null,
        elapsed: response ? Duration(milliseconds: ms) : null,
        bodyBytes: response ? bytes : 0,
        payload: response ? body : null,
        mocked: mocked,
      );
    }
  }

  List<ProblemKind> problems() => [
        for (final problem
            in findNetworkProblems(buildInspectionEntries(inspector.events)))
          problem.kind,
      ];

  test('finds each kind of problem, most urgent first', () {
    record('/image', bytes: 2 * 1024 * 1024);
    record('/report', ms: 1500);
    record('/orders/1', status: 500);
    record('/orders/2', status: 503);
    for (final id in [1, 2, 3]) {
      record('/users/$id');
    }
    record('/config');
    record('/config');
    for (final total in [1, '1']) {
      record('/price', body: {'total': total}, method: 'PUT');
    }
    for (var i = 0; i < 3; i++) {
      record('/auth/refresh', method: 'POST');
    }
    expect(problems(), ProblemKind.values);
  });

  test('ignores healthy, single, and simulated results', () {
    record('/a');
    record('/b', status: 500);
    record('/c', ms: 5000, mocked: true);
    expect(problems(), isEmpty);
  });

  test('a report is safe HTML that ECHO can open again', () async {
    record('/<script>', body: {'note': '</script><b>', 'password': 'hunter2'});
    inspector.log('<img src=x>', level: EchoLogLevel.error);
    final html = await buildBugReport(
      inspector.events,
      notes: '<i>Crash</i>',
      details: {'App': 'Shop & Co'},
    );
    expect(html, contains('&lt;i&gt;Crash'));
    expect(html, contains('Shop &amp; Co'));
    expect(html, isNot(contains('<img src=x>')));
    expect(html, isNot(contains('hunter2')));
    expect('</script>'.allMatches(html), hasLength(1));
    final restored = decodeEchoTrace(extractCapture(html)!);
    expect(encodeEchoTrace(restored), encodeEchoTrace(inspector.events));
  });

  test('reads only real tokens', () {
    expect(JwtToken.parse('a.b.c', 'x'), isNull);
    expect(JwtToken.parse('eyJhIjoxfQ.bm90anNvbg.s', 'x'), isNull);
    final token = JwtToken.parse('eyJhIjoxfQ.eyJleHAiOiJzb29uIn0.s', 'x')!;
    expect(token.expiresAt, isNull);
  });
}
