import 'package:echo_inspector_ui/src/presentation/widgets/entry_details/entry_details_scroll.dart';
import 'package:echo_inspector_ui/src/presentation/widgets/payload_browser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('large bodies scroll lazily from headers to the final line',
      (tester) async {
    final body =
        '${List.filled(1400, '    "field": "value",\n').join()}FINAL DATA';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: EntryDetailsScroll(
          children: const [Text('Headers')],
          payload: PayloadBrowser(payload: body),
        ),
      ),
    ));
    expect(find.text('Headers'), findsOneWidget);
    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(find.byType(SelectableText).evaluate().length, lessThan(4));
    final finalChunk = find.byWidgetPredicate(
      (widget) =>
          widget is SelectableText &&
          (widget.data?.endsWith('FINAL DATA') ?? false),
    );
    expect(finalChunk, findsNothing);
    expect(find.byTooltip('Next payload page'), findsNothing);

    final position = tester
        .state<ScrollableState>(
          find.byType(Scrollable).first,
        )
        .position;
    for (var step = 0; step < 80 && finalChunk.evaluate().isEmpty; step++) {
      final next = position.pixels + 1200;
      position.jumpTo(next.clamp(0.0, position.maxScrollExtent));
      await tester.pump();
    }
    expect(finalChunk, findsOneWidget);
    expect(find.byType(SelectableText).evaluate().length, lessThan(4));
  });

  testWidgets('shows formatted JSON and delegates full-report copying',
      (tester) async {
    var copied = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              PayloadBrowser(
                payload: '{"order":{"id":42}}',
                onCopy: () => copied = true,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('{\n  "order": {\n    "id": 42\n  }\n}'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy payload report'));
    expect(copied, isTrue);
  });

  testWidgets('keeps console text and capture notices readable',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [PayloadBrowser(payload: '[Console text omitted]')],
          ),
        ),
      ),
    );

    expect(find.text('[Console text omitted]'), findsOneWidget);
  });
}
