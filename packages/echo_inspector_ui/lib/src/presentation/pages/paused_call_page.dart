import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';

import '../inspector_theme.dart';

Future<void> openPausedCall(
  BuildContext context,
  EchoBreakpoints breakpoints,
  EchoPausedCall call,
) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => InspectorTheme(
          child: PausedCallPage(breakpoints: breakpoints, call: call),
        ),
      ),
    );

/// Edits one held call. Leaving the page keeps the call waiting.
class PausedCallPage extends StatefulWidget {
  const PausedCallPage({
    super.key,
    required this.breakpoints,
    required this.call,
  });

  final EchoBreakpoints breakpoints;
  final EchoPausedCall call;

  @override
  State<PausedCallPage> createState() => _PausedCallPageState();
}

class _PausedCallPageState extends State<PausedCallPage> {
  final _form = GlobalKey<FormState>();
  late final _status =
      TextEditingController(text: '${widget.call.statusCode ?? ''}');
  late final _headers = TextEditingController(
    text: [
      for (final header in widget.call.headers.entries)
        '${header.key}: ${header.value}',
    ].join('\n'),
  );
  late final _body = TextEditingController(text: widget.call.body);

  @override
  void dispose() {
    _status.dispose();
    _headers.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final call = widget.call;
    const mono = TextStyle(fontFamily: 'monospace');
    return Scaffold(
      appBar: AppBar(title: Text('Paused ${call.stage.name}')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: ListenableBuilder(
              // The app can cancel a call, or its wait can time out.
              listenable: widget.breakpoints,
              builder: (context, _) => Form(
                key: _form,
                child: Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          SelectableText('${call.method}  ${call.url}'),
                          if (call.statusCode != null) ...[
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _status,
                              keyboardType: TextInputType.number,
                              decoration:
                                  const InputDecoration(labelText: 'Status'),
                              validator: (value) {
                                final status = int.tryParse(value!.trim());
                                return status == null ||
                                        status < 100 ||
                                        status > 599
                                    ? 'Enter 100 to 599'
                                    : null;
                              },
                            ),
                          ],
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _headers,
                            minLines: 2,
                            maxLines: 8,
                            autocorrect: false,
                            style: mono,
                            decoration: const InputDecoration(
                              labelText: 'Headers',
                              helperText: 'One per line, as Name: value',
                              alignLabelWithHint: true,
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) => _parse(value!) == null
                                ? 'Write each header as Name: value'
                                : null,
                          ),
                          const SizedBox(height: 16),
                          if (call.body == null)
                            const Text(
                              'This body cannot be edited here. It continues unchanged.',
                            )
                          else
                            TextFormField(
                              controller: _body,
                              minLines: 6,
                              maxLines: 20,
                              autocorrect: false,
                              enableSuggestions: false,
                              style: mono,
                              decoration: const InputDecoration(
                                labelText: 'Body',
                                alignLabelWithHint: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: call.isWaiting
                          ? Row(
                              children: [
                                TextButton(
                                  onPressed: () {
                                    call.fail();
                                    Navigator.pop(context);
                                  },
                                  child: const Text('Fail call'),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: _resume,
                                    child: const Text('Continue'),
                                  ),
                                ),
                              ],
                            )
                          : const Text('This call is no longer waiting.'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Map<String, String>? _parse(String text) {
    final headers = <String, String>{};
    for (final line in text.split('\n')) {
      if (line.trim().isEmpty) continue;
      final split = line.indexOf(':');
      final name = split < 0 ? '' : line.substring(0, split).trim();
      if (!RegExp(r"^[!#$%&'*+.^_`|~0-9A-Za-z-]+$").hasMatch(name)) return null;
      headers[name] = line.substring(split + 1).trim();
    }
    return headers;
  }

  void _resume() {
    if (!_form.currentState!.validate()) return;
    final call = widget.call;
    call.resume(
      headers: _parse(_headers.text)!,
      body: call.body == null ? null : _body.text,
      statusCode:
          call.statusCode == null ? null : int.parse(_status.text.trim()),
    );
    Navigator.pop(context);
  }
}
