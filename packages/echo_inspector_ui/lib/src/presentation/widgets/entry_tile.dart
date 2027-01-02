import 'package:flutter/material.dart';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import '../inspector_theme.dart';
import '../models/activity_query.dart';
import '../models/inspection_entry.dart';

Color entryAccent(BuildContext context, InspectionEntry entry) {
  final colors = Theme.of(context).colorScheme;
  if (entry.failed) return inspectorFailure(context);
  if (entry.pending ||
      entry.isLog && entry.event.label == EchoLogLevel.warning.label ||
      entry.event.isWebConsole && entry.event.label == 'warn') {
    return colors.tertiary;
  }
  if (entry.cancelled) return colors.onSurfaceVariant;
  if (entry.partial) return colors.tertiary;
  if (entry.graphQlOutcomeUnavailable) return colors.onSurfaceVariant;
  if (entry.isLog && entry.event.details != null) {
    return tagColor(context, entry.event.details!);
  }
  final statusGroup = (entry.event.statusCode ?? 0) ~/ 100;
  if (statusGroup == 2) return inspectorSuccess(context);
  if (statusGroup == 3) return colors.secondary;
  return colors.primary;
}

/// A stable color for each log tag, so related logs stand out together.
Color tagColor(BuildContext context, String tag) {
  final hue = tag.codeUnits.fold(7, (hash, unit) => (hash * 31 + unit) % 360);
  final dark = Theme.of(context).brightness == Brightness.dark;
  return HSLColor.fromAHSL(1, hue.toDouble(), 0.6, dark ? 0.75 : 0.3).toColor();
}

String sourceLabel(NetworkSource source) => switch (source) {
      NetworkSource.http => 'HTTP',
      NetworkSource.webSocket => 'WebSocket',
      NetworkSource.webView => 'WebView',
      NetworkSource.protocol => 'Other protocols',
    };

/// A compact activity row with the endpoint and outcome visible together.
class EntryTile extends StatelessWidget {
  const EntryTile({super.key, required this.entry, required this.onTap});

  final InspectionEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = entryAccent(context, entry);
    final event = entry.event;
    final eventName = entry.socketEventName;
    final origin = switch (event.protocol) {
      NetworkProtocol.webSocket => '[SOCKET]',
      _
          when entry.isHttp &&
              (entry.platform == NetworkPlatform.web ||
                  event.source == NetworkSource.webView) =>
        '[WEB]',
      _ => null,
    };
    final tag = entry.mocked
        ? ['[MOCK]', if (origin != null) origin].join(' ')
        : origin;
    final title = switch (eventName) {
      _ when entry.isLog => [event.label, event.details].nonNulls.join(' · '),
      final name? => '${phaseLabel(event.phase)} · $name',
      _ when entry.isHttp && entry.path.isNotEmpty =>
        '${event.label}  ${entry.path}',
      _ => '${event.label} · ${phaseLabel(event.phase)}',
    };
    final sent = capturedBodySize(entry.sent);
    final received = capturedBodySize(entry.result);
    final secondary = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (tag != null) ...[
                        Text(tag,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w700,
                            )),
                        const SizedBox(width: 6),
                      ],
                      if (entry.pinned) ...[
                        Icon(
                          Icons.push_pin,
                          size: 13,
                          color: colors.primary,
                          semanticLabel: 'Pinned',
                        ),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color:
                                entry.isHttp || entry.isConsole ? accent : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  if (entry.origin.isNotEmpty)
                    Row(
                      children: [
                        if (entry.usesTls case final secure?) ...[
                          Icon(
                            secure ? Icons.lock_outline : Icons.lock_open,
                            size: 13,
                            color: colors.onSurfaceVariant,
                            semanticLabel: secure
                                ? 'Secure transport'
                                : 'Unencrypted transport',
                          ),
                          const SizedBox(width: 5),
                        ],
                        Expanded(
                          child: Text(
                            entry.origin,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: secondary,
                          ),
                        ),
                      ],
                    ),
                  if (entry.note case final note? when note.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  if (event.phase == NetworkPhase.console &&
                      (event.payload ?? event.details) != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        (event.payload ?? event.details)!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: secondary?.copyWith(fontFamily: 'monospace'),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 10,
                    runSpacing: 3,
                    children: [
                      Text(eventTime(entry.start), style: secondary),
                      if (entry.platform case final platform?)
                        Text(
                          [
                            if ((entry.sent?.client ?? event.client)
                                case final client?)
                              client,
                            platform.displayName,
                          ].join(' · '),
                          style: secondary,
                        ),
                      if (entry.isolate case final isolate?)
                        Text('Isolate: $isolate', style: secondary),
                      if (entry.trace case final flow?)
                        Text(
                          'Flow: ${flow.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: secondary,
                        ),
                      if (!entry.isLog &&
                              event.protocol != NetworkProtocol.http ||
                          event.source == NetworkSource.webView)
                        Text(
                            switch ((event.source, event.protocol)) {
                              (NetworkSource.webView, NetworkProtocol.http) =>
                                'WebView',
                              (
                                NetworkSource.webView,
                                NetworkProtocol.webSocket
                              ) =>
                                'WebView · WebSocket',
                              _ => event.protocol.displayName,
                            },
                            style: secondary),
                      if (entry.duration case final duration?)
                        Text(durationLabel(duration), style: secondary),
                      if (sent != null || received != null)
                        Text(
                          [
                            if (sent != null) '↑ $sent',
                            if (received != null) '↓ $received',
                          ].join('   '),
                          style: secondary,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (entry.isHttp || entry.failed && !entry.isConsole) ...[
              const SizedBox(width: 12),
              Text(
                statusLabel(entry),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
