import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_core/diagnostics.dart';
import '../enums/timeline_selection.dart';
import '../models/activity_query.dart';
import '../models/inspection_entry.dart';
import '../widgets/entry_details/entry_details_fields.dart';
import '../widgets/entry_details/entry_details_heading.dart';
import '../widgets/entry_details/entry_details_scroll.dart';
import '../widgets/entry_details/no_body_preview.dart';
import '../widgets/entry_tile.dart';
import '../widgets/payload_browser.dart';
import '../widgets/share_capture_button.dart';

class EntryDetailsPage extends StatelessWidget {
  const EntryDetailsPage({
    super.key,
    required this.entry,
    required this.sessionEvents,
  });

  final InspectionEntry entry;
  final List<NetworkEvent> Function() sessionEvents;

  @override
  Widget build(BuildContext context) {
    final event = entry.event;
    final showPayload = !entry.isHttp && _hasBody(event);
    return DefaultTabController(
      length:
          1 +
          (entry.isHttp ? 2 : (showPayload ? 1 : 0)) +
          (entry.failed ? 1 : 0),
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
              tooltip: 'Copy captured JSON',
              onPressed: () async {
                String message;
                try {
                  final json = encodeEchoTrace([
                    ?entry.request,
                    event,
                  ], pretty: true);
                  await Clipboard.setData(ClipboardData(text: json));
                  message = 'Capture copied';
                } on FormatException catch (error) {
                  message = error.message;
                } on PlatformException {
                  message = 'Could not copy the capture';
                }
                if (!context.mounted) return;
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(message)));
              },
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
              if (showPayload) const Tab(text: 'Payload'),
              if (entry.failed) const Tab(text: 'Error'),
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
                  children: [PayloadBrowser(payload: event.payload!)],
                ),
              if (entry.failed)
                EntryDetailsScroll(
                  children: [
                    EntryDetailsFields(
                      statusColor: entryAccent(context, entry),
                      values: {
                        'Status': statusLabel(entry),
                        'Details': ?event.details,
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
    return [
      EntryDetailsFields(
        statusColor: entryAccent(context, entry),
        values: {
          if (entry.isHttp) ...{
            'Method': event.label,
            if (entry.origin.isNotEmpty) 'Host': entry.origin,
            if (entry.path.isNotEmpty) 'Path': entry.path,
            'Status': statusLabel(entry),
          },
          'URL': ?event.url,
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
            'Sent': ?capturedBodySize(entry.sent),
            'Received': ?capturedBodySize(entry.result),
          },
          'Client': ?(entry.sent?.client ?? event.client),
          'Protocol': event.protocol.displayName,
          if (event.protocol == NetworkProtocol.graphQl && !entry.pending) ...{
            if (event.statusCode case final status?) 'HTTP status': '$status',
            'GraphQL outcome': graphQlOutcomeLabel(event.graphQlOutcome),
          },
          if (event.source != NetworkSource.http)
            'Source': sourceLabel(event.source),
          if (entry.usesTls case final secure?)
            'Transport': secure ? 'Encrypted' : 'Unencrypted',
          'Details': ?event.details,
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

  Widget _httpCapturePanel(BuildContext context, NetworkEvent? event) {
    return EntryDetailsScroll(
      children: [
        ..._captureFields(context, event),
        if (_hasBody(event)) ...[
          const EntryDetailsHeading('Body preview'),
          PayloadBrowser(payload: event!.payload!),
        ] else
          const NoBodyPreview(),
      ],
    );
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
          'Content type': ?capturedHeader(event, 'content-type'),
          (event.bodyBytes == null ? 'Declared size' : 'Body size'):
              ?capturedBodySize(event),
          'Details': ?event.details,
        },
      ),
      if (event.phase == NetworkPhase.request &&
          entry.uri?.hasQuery == true) ...[
        const EntryDetailsHeading('Query parameters'),
        EntryDetailsFields(values: _queryFields(entry.uri!)),
      ],
      if (event.headers.isNotEmpty) ...[
        const EntryDetailsHeading('Headers'),
        EntryDetailsFields(values: event.headers),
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
