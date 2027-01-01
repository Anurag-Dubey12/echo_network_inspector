import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';

import '../inspector_theme.dart';
import '../widgets/endpoint_fields.dart';

/// Opens an editor for a breakpoint. Returns true after saving.
Future<bool> openBreakpointEditor(
  BuildContext context,
  EchoBreakpoints breakpoints, {
  EchoBreakpoint? current,
  EchoBreakpoint? draft,
}) async =>
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => InspectorTheme(
          child: BreakpointEditorPage(
            breakpoints: breakpoints,
            current: current,
            draft: draft,
          ),
        ),
      ),
    ) ??
    false;

class BreakpointEditorPage extends StatefulWidget {
  const BreakpointEditorPage({
    super.key,
    required this.breakpoints,
    this.current,
    this.draft,
  });

  final EchoBreakpoints breakpoints;
  final EchoBreakpoint? current;
  final EchoBreakpoint? draft;

  @override
  State<BreakpointEditorPage> createState() => _BreakpointEditorPageState();
}

class _BreakpointEditorPageState extends State<BreakpointEditorPage> {
  final _form = GlobalKey<FormState>();
  late final EchoBreakpoint? _initial = widget.current ?? widget.draft;
  late final _url = TextEditingController(text: _initial?.url);
  late String? _method = _initial?.method;
  late bool _onRequest = _initial?.onRequest ?? true;
  late bool _onResponse = _initial?.onResponse ?? false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(
            widget.current == null ? 'New breakpoint' : 'Edit breakpoint',
          ),
          actions: [
            TextButton(
              onPressed: _onRequest || _onResponse ? _save : null,
              child: const Text('Save'),
            ),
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
                    EndpointFields(
                      url: _url,
                      method: _method,
                      onMethodChanged: (value) =>
                          setState(() => _method = value),
                    ),
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Pause before the request is sent'),
                      value: _onRequest,
                      onChanged: (value) => setState(() => _onRequest = value!),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title:
                          const Text('Pause before the app gets the response'),
                      value: _onResponse,
                      onChanged: (value) =>
                          setState(() => _onResponse = value!),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'A paused call continues unchanged after ${widget.breakpoints.timeout.inMinutes} minutes.',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  void _save() {
    if (!_form.currentState!.validate()) return;
    final rule = EchoBreakpoint(
      url: _url.text.trim(),
      method: _method,
      onRequest: _onRequest,
      onResponse: _onResponse,
      enabled: widget.current?.enabled ?? true,
    );
    if (widget.current case final current?) {
      widget.breakpoints.replace(current, rule);
    } else {
      widget.breakpoints.add(rule);
    }
    Navigator.pop(context, true);
  }
}
