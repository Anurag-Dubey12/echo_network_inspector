import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import '../../infrastructure/capture_report.dart';
import '../dialogs/pin_note_dialog.dart';
import '../dialogs/socket_message_dialog.dart';
import '../enums/timeline_selection.dart';
import '../models/activity_query.dart';
import '../models/inspection_entry.dart';
import '../models/jwt_token.dart';
import '../models/mock_draft.dart';
import '../widgets/entry_details/entry_details_fields.dart';
import '../widgets/entry_details/entry_details_heading.dart';
import '../widgets/entry_details/entry_details_scroll.dart';
import '../widgets/entry_details/no_body_preview.dart';
import '../widgets/entry_tile.dart';
import '../widgets/image_preview.dart';
import '../widgets/payload_browser.dart';
import '../widgets/replay_call_button.dart';
import '../widgets/share_capture_button.dart';
import 'breakpoint_editor_page.dart';
import 'mock_editor_page.dart';
import 'token_page.dart';

class EntryDetailsPage extends StatelessWidget {
  const EntryDetailsPage({
    super.key,
    required this.entry,
    required this.sessionEvents,
    this.inspector,
  });

  final InspectionEntry entry;
  final List<NetworkEvent> Function() sessionEvents;
  final EchoNetworkInspector? inspector;

  @override
  Widget build(BuildContext context) {
    final event = entry.event;
    final showPayload = !entry.isHttp && _hasBody(event);
    final showError = entry.failed && !entry.isLog;
    return DefaultTabController(
      length:
          1 + (entry.isHttp ? 2 : (showPayload ? 1 : 0)) + (showError ? 1 : 0),
      // The message is what a log is for, so open it first.
      initialIndex: entry.isLog && showPayload ? 1 : 0,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            entry.isHttp ? '${event.label}  ${entry.title}' : entry.title,
          ),
          actions: [
            ShareCaptureButton(
              events: sessionEvents,
              fileName: 'echo-session-${entry.session}.json',
              label: 'Share session',
            ),
            IconButton(
              tooltip: 'Copy ECHO report',
              onPressed: () => _copyReport(context),
              icon: const Icon(Icons.copy_outlined),
            ),
          ],
          bottom: TabBar(
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            tabs: [
              const Tab(text: 'Overview'),
              if (entry.isHttp) ...[
                const Tab(text: 'Request'),
                const Tab(text: 'Response'),
              ],
              if (showPayload) Tab(text: entry.isLog ? 'Message' : 'Payload'),
              if (showError) const Tab(text: 'Error'),
            ],
          ),
        ),
        body: SafeArea(
          child: TabBarView(
            children: [
              EntryDetailsScroll(children: _overview(context)),
              if (entry.isHttp) ...[
                _httpCapturePanel(context, entry.sent),
                _httpCapturePanel(context, entry.result),
              ],
              if (showPayload)
                EntryDetailsScroll(
                  payload: _payloadPreview(context, event),
                  children: const [],
                ),
              if (showError)
                EntryDetailsScroll(
                  children: [
                    EntryDetailsFields(
                      statusColor: entryAccent(context, entry),
                      values: {
                        'Status': statusLabel(entry),
                        if (event.details case final value?) 'Details': value,
                      },
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _overview(BuildContext context) {
    final event = entry.event;
    final request = entry.sent;
    final liveInspector = inspector;
    final curl = request == null ? null : buildEchoCurl(request);
    return [
      Wrap(
        children: [
          if (!entry.pending &&
              request != null &&
              liveInspector != null &&
              liveInspector.prepareReplay(request) != null)
            ReplayCallButton(inspector: liveInspector, request: request),
          if (curl != null)
            TextButton.icon(
              onPressed: () => _copy(
                context,
                curl.command,
                curl.bodyOmitted
                    ? 'cURL copied without the request body'
                    : 'cURL copied',
              ),
              icon: const Icon(Icons.terminal, size: 18),
              label: const Text('Copy cURL'),
            ),
          if (liveInspector != null &&
              liveInspector.isCapturing &&
              canMock(entry)) ...[
            TextButton.icon(
              onPressed: () => _mock(context, liveInspector),
              icon: const Icon(Icons.theater_comedy_outlined, size: 18),
              label: const Text('Mock this call'),
            ),
            TextButton.icon(
              onPressed: () => _addBreakpoint(context, liveInspector),
              icon: const Icon(Icons.pause_circle_outline, size: 18),
              label: const Text('Pause next time'),
            ),
          ],
          if (liveInspector != null && liveInspector.isCapturing) ...[
            TextButton.icon(
              onPressed: () => _pin(context, liveInspector),
              icon: const Icon(Icons.push_pin_outlined, size: 18),
              label: Text(entry.pinned ? 'Edit note' : 'Pin'),
            ),
            if (entry.pinned)
              TextButton.icon(
                onPressed: () => liveInspector.unpin(entry.sent ?? event),
                icon: const Icon(Icons.close, size: 18),
                label: const Text('Unpin'),
              ),
          ],
          if (liveInspector != null) ..._liveActions(context, liveInspector),
          if (entry.trace != null)
            TextButton.icon(
              onPressed: () => Navigator.pop(context, TimelineSelection.flow),
              icon: const Icon(Icons.filter_alt_outlined, size: 18),
              label: const Text('View this flow'),
            ),
        ],
      ),
      EntryDetailsFields(
        statusColor: entryAccent(context, entry),
        values: {
          if (entry.note case final note? when note.isNotEmpty) 'Note': note,
          if (entry.isHttp) ...{
            'Method': event.label,
            if (entry.origin.isNotEmpty) 'Host': entry.origin,
            if (entry.path.isNotEmpty) 'Path': entry.path,
            'Status': statusLabel(entry),
          },
          if (event.url case final value?) 'URL': value,
          'Started': _timestamp(entry.start),
          if (!entry.pending && entry.isHttp)
            'Finished': _timestamp(event.time),
          if (entry.duration case final duration?)
            'Duration': durationLabel(duration),
          if (event.headersElapsed case final duration?)
            'Time to headers': durationLabel(duration),
          if (event.streamElapsed case final duration?)
            'Stream lifetime': durationLabel(duration),
          if (entry.isHttp) ...{
            if (capturedBodySize(entry.sent) case final value?) 'Sent': value,
            if (capturedBodySize(entry.result) case final value?)
              'Received': value,
          },
          if ((entry.sent?.client ?? event.client) case final value?)
            'Client': value,
          if (entry.screen case final screen?) 'Screen': screen,
          if (entry.isolate case final isolate?) 'Isolate': isolate,
          if (entry.platform case final platform?)
            'Platform': platform.displayName,
          if (entry.mocked) 'Mocked by ECHO': 'Yes',
          if (!entry.isLog) 'Protocol': event.protocol.displayName,
          if (entry.trace case final flow?) 'Flow': flow.label,
          if (event.protocol == NetworkProtocol.graphQl && !entry.pending) ...{
            if (event.statusCode case final status?) 'HTTP status': '$status',
            'GraphQL outcome': graphQlOutcomeLabel(event.graphQlOutcome),
          },
          if (event.source != NetworkSource.http && !entry.isLog)
            'Source': sourceLabel(event.source),
          if (entry.usesTls case final secure?)
            'Transport': secure ? 'Encrypted' : 'Unencrypted',
          if (event.details case final value?) 'Details': value,
        },
      ),
      if (!entry.isHttp && !_hasBody(event)) const NoBodyPreview(),
      if (!entry.pending) ...[
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => Navigator.pop(context, TimelineSelection.compare),
            icon: const Icon(Icons.compare_arrows, size: 18),
            label: Text(entry.isHttp ? 'Compare call' : 'Compare event'),
          ),
        ),
      ],
    ];
  }

  List<Widget> _liveActions(
    BuildContext context,
    EchoNetworkInspector inspector,
  ) {
    final tokens = findTokens(entry, inspector);
    final socket = entry.event.phase != NetworkPhase.received
        ? null
        : inspector.sockets.connections
            .where((connection) => connection.session == entry.session)
            .firstOrNull;
    return [
      if (tokens.isNotEmpty)
        TextButton.icon(
          onPressed: () => openTokens(context, tokens),
          icon: const Icon(Icons.key_outlined, size: 18),
          label: Text(tokens.length == 1 ? 'View token' : 'View tokens'),
        ),
      if (socket != null)
        TextButton.icon(
          onPressed: () => showSocketMessageDialog(
            context,
            inspector.sockets,
            socket,
            initialText: inspector.payloadForDisplay(entry.event) ?? '',
          ),
          icon: const Icon(Icons.move_to_inbox_outlined, size: 18),
          label: const Text('Edit and send to app'),
        ),
    ];
  }

  Widget _httpCapturePanel(BuildContext context, NetworkEvent? event) {
    final image = event == null ? null : inspector?.imageForDisplay(event);
    final hasBody = image == null && _hasBody(event);
    return EntryDetailsScroll(
      payload: hasBody ? _payloadPreview(context, event!) : null,
      children: [
        ..._captureFields(context, event),
        if (image != null) ...[
          const EntryDetailsHeading('Image preview'),
          ImagePreview(bytes: image),
        ] else if (hasBody)
          const EntryDetailsHeading('Body preview')
        else
          const NoBodyPreview(),
      ],
    );
  }

  Widget _payloadPreview(BuildContext context, NetworkEvent event) =>
      PayloadBrowser(
        payload: inspector?.payloadForDisplay(event) ?? event.payload!,
        onCopy: () => _copyReport(context),
        // Copies leave the app, so they use the redacted capture.
        onCopyBody: () => _copy(context, event.payload!, 'Body copied'),
      );

  Future<void> _mock(
    BuildContext context,
    EchoNetworkInspector inspector,
  ) async {
    final draft = draftMock(entry, inspector);
    final saved = await openMockEditor(
      context,
      inspector.mocks,
      draft: draft.mock,
      notice: draft.notice,
    );
    if (saved && context.mounted) {
      _notify(context, 'Mock active for matching calls');
    }
  }

  Future<void> _pin(
    BuildContext context,
    EchoNetworkInspector inspector,
  ) async {
    final note = await showPinNoteDialog(context, note: entry.note ?? '');
    if (note != null) inspector.pin(entry.sent ?? entry.event, note: note);
  }

  Future<void> _addBreakpoint(
    BuildContext context,
    EchoNetworkInspector inspector,
  ) async {
    final saved = await openBreakpointEditor(
      context,
      inspector.breakpoints,
      draft: EchoBreakpoint(
        url: entryEndpoint(entry),
        method: entry.event.label,
      ),
    );
    if (saved && context.mounted) {
      _notify(context, 'The next matching call will pause');
    }
  }

  Future<void> _copy(BuildContext context, String text, String message) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      message = 'Could not copy to the clipboard';
    }
    if (context.mounted) _notify(context, message);
  }

  void _notify(BuildContext context, String message) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(message)));

  Future<void> _copyReport(BuildContext context) async {
    final events = entry.isHttp ? sessionEvents() : [entry.event];
    var message = 'Report copied';
    try {
      final report = await buildCaptureReport(
        events.isEmpty
            ? [if (entry.request case final request?) request, entry.event]
            : events,
      );
      if (!context.mounted) return;
      await Clipboard.setData(ClipboardData(text: report));
    } on PlatformException {
      message = 'Could not copy the report';
    }
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  List<Widget> _captureFields(BuildContext context, NetworkEvent? event) {
    if (event == null) return [];
    return [
      EntryDetailsFields(
        statusColor: entryAccent(context, entry),
        values: {
          (event.phase == NetworkPhase.request ? 'Sent at' : 'Captured at'):
              _timestamp(event.time),
          if (event.statusCode case final status?) 'Status': '$status',
          if (capturedHeader(event, 'content-type') case final value?)
            'Content type': value,
          if (capturedBodySize(event) case final size?)
            (event.bodyBytes == null ? 'Declared size' : 'Body size'): size,
          if (event.details case final value?) 'Details': value,
        },
      ),
      if (event.phase == NetworkPhase.request &&
          entry.uri?.hasQuery == true) ...[
        const EntryDetailsHeading('Query parameters'),
        EntryDetailsFields(values: _queryFields(entry.uri!)),
      ],
      if (event.headers.isNotEmpty) ...[
        const EntryDetailsHeading('Headers'),
        EntryDetailsFields(
          values: inspector?.headersForDisplay(event) ?? event.headers,
        ),
      ],
    ];
  }
}

bool _hasBody(NetworkEvent? event) => event?.payload?.trim().isNotEmpty == true;

String _timestamp(DateTime time) =>
    time.toLocal().toIso8601String().replaceFirst('T', ' ');

Map<String, String> _queryFields(Uri uri) {
  try {
    return uri.queryParametersAll.map(
      (name, values) => MapEntry(name, values.join(', ')),
    );
  } on FormatException {
    return {'Query': 'Unavailable'};
  }
}
