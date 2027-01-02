import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../infrastructure/capture_file.dart';
import '../../infrastructure/capture_share.dart';
import '../dialogs/socket_message_dialog.dart';
import '../inspector_theme.dart';
import '../widgets/entry_details/entry_details_heading.dart';
import 'breakpoint_editor_page.dart';
import 'mock_editor_page.dart';
import 'paused_call_page.dart';

/// How many simulations are switched on.
int activeSimulations(EchoNetworkInspector inspector) =>
    inspector.mocks.activeCount +
    inspector.breakpoints.activeCount +
    (inspector.mocks.server == null ? 0 : 1) +
    (inspector.mocks.network == EchoNetworkPreset.normal ? 0 : 1);

Future<void> openSimulation(
  BuildContext context,
  EchoNetworkInspector inspector,
) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => InspectorTheme(
          child: SimulationPage(inspector: inspector),
        ),
      ),
    );

/// Starts answering calls from a capture and explains the result.
void serveCapture(
  BuildContext context,
  EchoNetworkInspector inspector,
  List<NetworkEvent> events,
  String name,
) {
  final server = EchoCaptureServer(events, name: name);
  final count = server.responseCount;
  if (count > 0) inspector.mocks.serve(server);
  final skipped =
      server.skippedCount == 0 ? '' : ' ${server.skippedCount} skipped.';
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      content: Text(
        count == 0
            ? 'This capture has no complete HTTP responses to serve'
            : 'Serving $count saved ${count == 1 ? 'response' : 'responses'}.$skipped',
      ),
    ),
  );
}

/// Network conditions, the capture server, breakpoints, and mocks.
class SimulationPage extends StatefulWidget {
  const SimulationPage({super.key, required this.inspector});

  final EchoNetworkInspector inspector;

  @override
  State<SimulationPage> createState() => _SimulationPageState();
}

class _SimulationPageState extends State<SimulationPage> {
  bool _opening = false;

  EchoMocks get _mocks => widget.inspector.mocks;
  EchoBreakpoints get _breakpoints => widget.inspector.breakpoints;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(
          [_mocks, _breakpoints, widget.inspector.sockets],
        ),
        builder: (context, _) => Scaffold(
          appBar: AppBar(
            title: const Text('Simulate'),
            actions: [
              if (activeSimulations(widget.inspector) > 0)
                TextButton(
                  onPressed: _turnOff,
                  child: const Text('Turn all off'),
                ),
            ],
          ),
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  children: [
                    const Text(
                      'Applies to Dio and package:http calls, and to every Dart call with automatic capture.',
                    ),
                    ..._network(),
                    ..._server(context),
                    ..._breakpointRules(context),
                    ..._mockRules(context),
                    ..._sockets(context),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  /// Rules stay in the list so they can be switched on again.
  void _turnOff() {
    _mocks
      ..network = EchoNetworkPreset.normal
      ..serve(null);
    for (final rule in _mocks.rules.where((rule) => rule.enabled)) {
      _mocks.replace(rule, rule.withEnabled(false));
    }
    for (final rule in _breakpoints.rules.where((rule) => rule.enabled)) {
      _breakpoints.replace(rule, rule.withEnabled(false));
    }
    _breakpoints.resumeAll();
  }

  List<Widget> _network() => [
        const EntryDetailsHeading('Network'),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final preset in EchoNetworkPreset.values)
              ChoiceChip(
                label: Text(preset.label),
                selected: _mocks.network == preset,
                onSelected: (_) => _mocks.network = preset,
              ),
          ],
        ),
      ];

  List<Widget> _server(BuildContext context) {
    final server = _mocks.server;
    return [
      const EntryDetailsHeading('Saved capture as server'),
      if (server == null) ...[
        const Text(
          'Answer calls with the responses in a saved JSON capture. No backend is needed.',
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: _opening ? null : () => _openCapture(context),
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: const Text('Choose capture'),
          ),
        ),
      ] else ...[
        Text(
          '${server.name ?? 'Capture'} · ${server.responseCount} saved ${server.responseCount == 1 ? 'response' : 'responses'}',
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Send other calls to the real server'),
          subtitle:
              const Text('When off, calls missing from the capture fail.'),
          value: _mocks.allowsUnmatched,
          onChanged: (allow) => _mocks.serve(server, allowUnmatched: allow),
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: () {
                server.restart();
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                  const SnackBar(
                    content: Text('Starting from the first responses'),
                  ),
                );
              },
              child: const Text('Start over'),
            ),
            TextButton(
              onPressed: () => _mocks.serve(null),
              child: const Text('Stop serving'),
            ),
          ],
        ),
      ],
    ];
  }

  List<Widget> _breakpointRules(BuildContext context) => [
        const EntryDetailsHeading('Breakpoints'),
        for (final call in _breakpoints.paused)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.pause_circle_outline),
            title: Text(
                '${call.method}  ${Uri.tryParse(call.url)?.path ?? call.url}'),
            subtitle: Text('Waiting before the ${call.stage.name}'),
            onTap: () => openPausedCall(context, _breakpoints, call),
          ),
        for (final rule in _breakpoints.rules)
          _RuleTile(
            title: '${rule.method ?? 'ANY'}  ${rule.url}',
            subtitle: [
              if (rule.onRequest) 'request',
              if (rule.onResponse) 'response',
            ].join(' and ').replaceFirstMapped(
                  RegExp('^.'),
                  (match) => 'Pauses ${match[0]}',
                ),
            enabled: rule.enabled,
            onChanged: (enabled) =>
                _breakpoints.replace(rule, rule.withEnabled(enabled)),
            onTap: () =>
                openBreakpointEditor(context, _breakpoints, current: rule),
            removeLabel: 'Remove breakpoint',
            onRemove: () => _breakpoints.remove(rule),
          ),
        if (_breakpoints.rules.isEmpty)
          const Text('Pause a call to edit it before it continues.'),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => openBreakpointEditor(context, _breakpoints),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add breakpoint'),
          ),
        ),
      ];

  List<Widget> _mockRules(BuildContext context) => [
        const EntryDetailsHeading('Mock responses'),
        for (final rule in _mocks.rules)
          _RuleTile(
            title: [
              '${rule.method ?? 'ANY'}  ${rule.url}',
              if (rule.operation case final name?) name,
            ].join(' · '),
            subtitle: _summary(rule),
            enabled: rule.enabled,
            onChanged: (enabled) =>
                _mocks.replace(rule, rule.withEnabled(enabled)),
            onTap: () => openMockEditor(context, _mocks, current: rule),
            removeLabel: 'Remove mock',
            onRemove: () => _mocks.remove(rule),
          ),
        if (_mocks.rules.isEmpty)
          const Text(
            'No mocks yet. Add one here, or open a captured call and choose Mock this call.',
          ),
        Wrap(
          children: [
            TextButton.icon(
              onPressed: () => openMockEditor(context, _mocks),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add mock'),
            ),
            TextButton.icon(
              onPressed: _opening ? null : () => _importMocks(context),
              icon: const Icon(Icons.folder_open_outlined, size: 18),
              label: const Text('Import mocks'),
            ),
            if (_mocks.rules.isNotEmpty)
              TextButton.icon(
                onPressed: () => _shareMocks(context),
                icon: const Icon(Icons.ios_share_rounded, size: 18),
                label: const Text('Share mocks'),
              ),
          ],
        ),
      ];

  List<Widget> _sockets(BuildContext context) {
    final sockets = widget.inspector.sockets;
    return [
      const EntryDetailsHeading('WebSocket messages'),
      if (sockets.connections.isEmpty)
        const Text(
          'Open WebSocket connections appear here, so you can send the app a message of your own.',
        ),
      for (final connection in sockets.connections)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.cable),
          title: Text(connection.url),
          subtitle: const Text('Send a message to the app'),
          onTap: () => showSocketMessageDialog(context, sockets, connection),
        ),
    ];
  }

  Future<void> _shareMocks(BuildContext context) async {
    // Mock bodies can hold real values copied from a live call.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Share mocks?'),
        content: const Text(
          'Mock responses are shared exactly as written. Check them for tokens and personal data first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Share'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final box = context.findRenderObject();
    try {
      await shareEchoCapture(
        encodeEchoMocks(_mocks.rules),
        fileName: 'echo-mocks.json',
        mimeType: 'application/json',
        asFile: true,
        origin: box is RenderBox && box.hasSize
            ? box.localToGlobal(Offset.zero) & box.size
            : null,
      );
    } on PlatformException {
      if (context.mounted) _notify(context, 'Could not share the mocks');
    } on MissingPluginException {
      if (context.mounted) {
        _notify(context, 'Sharing files is not available on this platform');
      }
    }
  }

  Future<void> _importMocks(BuildContext context) =>
      _pickFile(context, () async {
        final mocks = await pickEchoMocks();
        if (mocks == null || !context.mounted) return;
        final count = _mocks.import(mocks);
        _notify(
          context,
          count == 0
              ? 'These mocks are already in the list'
              : '$count ${count == 1 ? 'mock' : 'mocks'} added',
        );
      });

  void _notify(BuildContext context, String message) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(message)));

  String _summary(EchoMock rule) => [
        switch (rule.outcome) {
          EchoMockOutcome.response => 'Responds ${rule.statusCode}',
          EchoMockOutcome.connectionError => 'Connection error',
          EchoMockOutcome.latency => 'Real response',
        },
        if (rule.delay > Duration.zero) 'after ${rule.delay.inMilliseconds} ms',
      ].join(' ');

  Future<void> _openCapture(BuildContext context) =>
      _pickFile(context, () async {
        final capture = await pickEchoCapture();
        if (capture != null && context.mounted) {
          serveCapture(context, widget.inspector, capture.events, capture.name);
        }
      });

  Future<void> _pickFile(
    BuildContext context,
    Future<void> Function() open,
  ) async {
    setState(() => _opening = true);
    String? problem;
    try {
      await open();
    } on FormatException catch (error) {
      problem = error.message;
    } on Exception {
      problem = 'Could not read the selected file.';
    } finally {
      if (mounted) setState(() => _opening = false);
    }
    if (problem != null && context.mounted) _notify(context, problem);
  }
}

class _RuleTile extends StatelessWidget {
  const _RuleTile({
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onChanged,
    required this.onTap,
    required this.removeLabel,
    required this.onRemove,
  });

  final String title;
  final String subtitle;
  final bool enabled;
  final ValueChanged<bool> onChanged;
  final VoidCallback onTap;
  final String removeLabel;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        onTap: onTap,
        leading: Switch(value: enabled, onChanged: onChanged),
        title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle),
        trailing: IconButton(
          tooltip: removeLabel,
          onPressed: onRemove,
          icon: const Icon(Icons.delete_outline),
        ),
      );
}
