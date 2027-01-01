import 'dart:convert';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';

import '../inspector_theme.dart';

/// Opens an editor for a new mock, or for [current] when provided.
///
/// [draft] fills the form from a captured call. Returns true after saving.
Future<bool> openMockEditor(
  BuildContext context,
  EchoMocks mocks, {
  EchoMock? current,
  EchoMock? draft,
  String? notice,
}) async =>
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => Theme(
          data: inspectorTheme(),
          child: MockEditorPage(
            mocks: mocks,
            current: current,
            draft: draft,
            notice: notice,
          ),
        ),
      ),
    ) ??
    false;

class MockEditorPage extends StatefulWidget {
  const MockEditorPage({
    super.key,
    required this.mocks,
    this.current,
    this.draft,
    this.notice,
  });

  final EchoMocks mocks;
  final EchoMock? current;
  final EchoMock? draft;
  final String? notice;

  @override
  State<MockEditorPage> createState() => _MockEditorPageState();
}

class _MockEditorPageState extends State<MockEditorPage> {
  static const _methods = [
    'GET',
    'POST',
    'PUT',
    'PATCH',
    'DELETE',
    'HEAD',
    'OPTIONS',
  ];

  final _form = GlobalKey<FormState>();
  late final EchoMock? _initial = widget.current ?? widget.draft;
  late final _url = TextEditingController(text: _initial?.url);
  late final _status =
      TextEditingController(text: '${_initial?.statusCode ?? 200}');
  late final _delay =
      TextEditingController(text: '${_initial?.delay.inMilliseconds ?? 0}');
  late final _body = TextEditingController(text: _initial?.bodyText);
  late String? _method = _initial?.method;
  late EchoMockOutcome _outcome = _initial?.outcome ?? EchoMockOutcome.response;

  @override
  void dispose() {
    _url.dispose();
    _status.dispose();
    _delay.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final responds = _outcome == EchoMockOutcome.response;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.current == null ? 'New mock' : 'Edit mock'),
        actions: [
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (widget.notice case final notice?) ...[
                    Text(notice),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    controller: _url,
                    autocorrect: false,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'URL',
                      hintText: '/orders/*',
                      helperText:
                          'Use * as a wildcard. Start with / to match every host.',
                      helperMaxLines: 2,
                    ),
                    validator: (value) => (value?.trim() ?? '').isEmpty
                        ? 'Enter a path or URL'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  DropdownButton<String?>(
                    value: _method,
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem(child: Text('Any method')),
                      for (final method in {
                        ..._methods,
                        if (_method case final custom?) custom,
                      })
                        DropdownMenuItem(value: method, child: Text(method)),
                    ],
                    onChanged: (value) => setState(() => _method = value),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final (outcome, label) in const [
                        (EchoMockOutcome.response, 'Response'),
                        (EchoMockOutcome.connectionError, 'Connection error'),
                        (EchoMockOutcome.latency, 'Delay only'),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: _outcome == outcome,
                          onSelected: (_) => setState(() => _outcome = outcome),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (responds) ...[
                        Expanded(
                          child: TextFormField(
                            controller: _status,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Status',
                            ),
                            validator: (value) =>
                                _number(value, 100, 599, '100 to 599'),
                          ),
                        ),
                        const SizedBox(width: 16),
                      ],
                      Expanded(
                        child: TextFormField(
                          controller: _delay,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Delay (ms)',
                          ),
                          validator: (value) =>
                              _number(value, 0, 600000, '0 to 600000'),
                        ),
                      ),
                    ],
                  ),
                  if (responds) ...[
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _body,
                      minLines: 8,
                      maxLines: 20,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: const TextStyle(fontFamily: 'monospace'),
                      decoration: const InputDecoration(
                        labelText: 'Response body',
                        alignLabelWithHint: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 4),
                    // Broken JSON is a useful test case, so warn and allow it.
                    ValueListenableBuilder(
                      valueListenable: _body,
                      builder: (context, value, _) => Text(
                        _looksBroken(value.text)
                            ? 'This body is not valid JSON.'
                            : '',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.tertiary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? _number(String? value, int min, int max, String range) {
    final number = int.tryParse(value?.trim() ?? '');
    return number == null || number < min || number > max
        ? 'Enter $range'
        : null;
  }

  bool _looksBroken(String text) {
    final body = text.trimLeft();
    if (!body.startsWith('{') && !body.startsWith('[')) return false;
    try {
      jsonDecode(body);
      return false;
    } on FormatException {
      return true;
    }
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final url = _url.text.trim();
    final delay = Duration(milliseconds: int.parse(_delay.text.trim()));
    final enabled = widget.current?.enabled ?? true;
    final initial = _initial;
    // Keep binary bodies intact when only another field changed.
    final unchangedBody = initial != null && initial.bodyText == _body.text;
    final EchoMock mock;
    try {
      mock = switch (_outcome) {
        EchoMockOutcome.response => EchoMock(
            url: url,
            method: _method,
            statusCode: int.parse(_status.text.trim()),
            headers: initial?.headers ??
                // Broken JSON is still served as JSON so clients try to parse it.
                {
                  if (_looksBroken(_body.text))
                    'content-type': 'application/json',
                },
            body: unchangedBody
                ? (initial.bodyBytes.isEmpty ? null : initial.bodyBytes)
                : _body.text,
            delay: delay,
            enabled: enabled,
          ),
        EchoMockOutcome.connectionError => EchoMock.connectionError(
            url: url,
            method: _method,
            delay: delay,
            enabled: enabled,
          ),
        EchoMockOutcome.latency => EchoMock.latency(
            url: url,
            method: _method,
            delay: delay,
            enabled: enabled,
          ),
      };
    } on ArgumentError {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(const SnackBar(content: Text('Check the mock URL')));
      return;
    }
    if (widget.current case final current?) {
      widget.mocks.replace(current, mock);
    } else {
      widget.mocks.add(mock);
    }
    Navigator.pop(context, true);
  }
}
