import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';

import '../inspector_theme.dart';
import 'mock_editor_page.dart';

/// Lists the session's mocks so they can be switched, edited, or removed.
class MockRulesPage extends StatelessWidget {
  const MockRulesPage({super.key, required this.mocks});

  final EchoMocks mocks;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: mocks,
        builder: (context, _) {
          final rules = mocks.rules;
          return Scaffold(
            appBar: AppBar(
              title: const Text('Mock responses'),
              actions: [
                if (rules.isNotEmpty)
                  TextButton(
                    onPressed: mocks.clear,
                    child: const Text('Remove all'),
                  ),
              ],
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () => openMockEditor(context, mocks),
              icon: const Icon(Icons.add),
              label: const Text('Add mock'),
            ),
            body: SafeArea(
              child: rules.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No mocks yet. Add one here, or open a captured call and choose Mock this call.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: rules.length,
                      itemBuilder: (context, index) {
                        final rule = rules[index];
                        return ListTile(
                          onTap: () =>
                              openMockEditor(context, mocks, current: rule),
                          leading: Switch(
                            value: rule.enabled,
                            onChanged: (enabled) => mocks.replace(
                              rule,
                              rule.withEnabled(enabled),
                            ),
                          ),
                          title: Text(
                            '${rule.method ?? 'ANY'}  ${rule.url}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(_summary(rule)),
                          trailing: IconButton(
                            tooltip: 'Remove mock',
                            onPressed: () => mocks.remove(rule),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        );
                      },
                    ),
            ),
          );
        },
      );

  String _summary(EchoMock rule) => [
        switch (rule.outcome) {
          EchoMockOutcome.response => 'Responds ${rule.statusCode}',
          EchoMockOutcome.connectionError => 'Connection error',
          EchoMockOutcome.latency => 'Real response',
        },
        if (rule.delay > Duration.zero) 'after ${rule.delay.inMilliseconds} ms',
      ].join(' ');
}

Future<void> openMockRules(BuildContext context, EchoMocks mocks) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Theme(
          data: inspectorTheme(),
          child: MockRulesPage(mocks: mocks),
        ),
      ),
    );
