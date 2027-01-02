import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../domain/enums/echo_log_level.dart';
import '../domain/enums/network_phase.dart';
import '../domain/enums/network_platform.dart';
import '../domain/enums/network_protocol.dart';
import '../domain/enums/network_source.dart';
import '../domain/network_event.dart';
import '../domain/network_trace.dart';
import 'capture_sanitizer.dart';
import 'display_preview.dart';
import 'graphql_outcome_classifier.dart';
import 'json_preview.dart';

/// Builds sanitized events and keeps their live-only previews apart.
///
/// Real values and image bytes stay here, so they never reach saved history,
/// copies, or exports.
final class CaptureEventFactory {
  CaptureEventFactory({
    required this.maxPayloadBytes,
    required this.capturePayloads,
    required bool capturePlainText,
    required Set<String> sensitiveKeys,
    required bool keepRealValues,
    bool metadataOnly = false,
  })  : sanitizer = CaptureSanitizer(
          maxPayloadBytes: maxPayloadBytes,
          capturePlainText: capturePlainText,
          sensitiveKeys: sensitiveKeys,
          metadataOnly: metadataOnly,
        ),
        _display = keepRealValues
            ? CaptureSanitizer(
                maxPayloadBytes: maxPayloadBytes,
                capturePlainText: capturePlainText,
                sensitiveKeys: sensitiveKeys,
                redactSensitiveValues: false,
              )
            : null;

  static const _maxImageBytes = 5 * 1024 * 1024;

  final int maxPayloadBytes;
  final bool capturePayloads;
  final CaptureSanitizer sanitizer;
  final CaptureSanitizer? _display;
  var _previews = Expando<DisplayPreview>();
  var _images = Expando<Uint8List>();

  Map<String, String> headersFor(NetworkEvent event) =>
      _previews[event]?.headers ?? event.headers;

  String? payloadFor(NetworkEvent event) =>
      _previews[event]?.payloadFor(event) ?? event.payload;

  Uint8List? imageFor(NetworkEvent event) => _images[event];

  /// Keeps the live previews when an entry is replaced by an equal one.
  void movePreviews(NetworkEvent from, NetworkEvent to) {
    _previews[to] = _previews[from];
    _images[to] = _images[from];
  }

  void clearPreviews() {
    _previews = Expando();
    _images = Expando();
  }

  /// Returns the event with the approximate memory its bodies retain.
  (NetworkEvent, int) log({
    required int id,
    required int session,
    required NetworkTrace? trace,
    required EchoLogLevel level,
    required String text,
    String? tag,
    String? screen,
  }) {
    var incomplete = !capturePayloads;
    final preview = capturePayloads
        ? sanitizer.logText(text, onIncomplete: () => incomplete = true)
        : null;
    final event = NetworkEvent(
      id: id,
      session: session,
      time: DateTime.now(),
      source: NetworkSource.protocol,
      platform: kIsWeb ? NetworkPlatform.web : null,
      protocol: NetworkProtocol.custom,
      phase: NetworkPhase.console,
      label: level.label,
      client: NetworkEvent.appLogClient,
      screen: _screen(screen),
      trace: _trace(trace),
      details: tag == null ? null : sanitizer.details(tag),
      payload: preview,
      payloadIncomplete: incomplete,
    );
    final display = preview?.contains(CaptureSanitizer.redactedValue) == true
        ? _display?.logText(text, onIncomplete: () {})
        : null;
    if (display != null) _previews[event] = DisplayPreview(payload: display);
    return (event, (preview?.length ?? 0) + (display?.length ?? 0));
  }

  /// Returns the event with the approximate memory its bodies retain.
  (NetworkEvent, int) traffic({
    required int id,
    required int session,
    required NetworkSource source,
    required NetworkPhase phase,
    required String label,
    required NetworkTrace? trace,
    required Map<String, Object?> headers,
    required bool mocked,
    DateTime? time,
    NetworkProtocol? protocol,
    Uri? uri,
    int? statusCode,
    Duration? elapsed,
    Duration? headersElapsed,
    Duration? streamElapsed,
    String? client,
    int? bodyBytes,
    String? details,
    Object? payload,
    String? contentType,
    String? screen,
    Map<String, String>? socketEventFields,
  }) {
    final eventProtocol = protocol ??
        switch (source) {
          NetworkSource.http => NetworkProtocol.http,
          NetworkSource.webSocket => NetworkProtocol.webSocket,
          NetworkSource.webView => NetworkProtocol.webView,
          NetworkSource.protocol => NetworkProtocol.custom,
        };
    var payloadIncomplete = !capturePayloads && payload != null;
    final hidden = _display == null ? null : <HiddenJson>[];
    final console = source == NetworkSource.webView &&
        phase == NetworkPhase.console &&
        payload is List;
    void markIncomplete() => payloadIncomplete = true;
    final preview = !capturePayloads
        ? null
        : console
            ? sanitizer.consoleText(payload, onIncomplete: markIncomplete)
            : sanitizer.payload(
                payload,
                contentType,
                onIncomplete: markIncomplete,
                hidden: hidden,
              );
    final event = NetworkEvent(
      id: id,
      session: session,
      time: time ?? DateTime.now(),
      source: source,
      platform: kIsWeb ? NetworkPlatform.web : null,
      protocol: eventProtocol,
      trace: _trace(trace),
      phase: phase,
      label: sanitizer.label(label),
      socketEventName: eventProtocol == NetworkProtocol.webSocket &&
              (phase == NetworkPhase.sent || phase == NetworkPhase.received)
          ? sanitizer.socketEventName(socketEventFields ?? payload)
          : null,
      url: uri == null ? null : sanitizer.url(uri),
      statusCode: statusCode,
      graphQlOutcome: protocol == NetworkProtocol.graphQl &&
              (phase == NetworkPhase.response || phase == NetworkPhase.error)
          ? classifyGraphQlResponse(payload, maxPayloadBytes)
          : null,
      elapsed: elapsed,
      headersElapsed: headersElapsed,
      streamElapsed: streamElapsed,
      client: client == null ? null : sanitizer.label(client),
      screen: _screen(screen),
      bodyBytes: bodyBytes,
      headers: sanitizer.headers(headers),
      // Other sources can put message text here. HTTP reports an error type.
      details: details == null ||
              sanitizer.metadataOnly && source != NetworkSource.http
          ? null
          : sanitizer.details(details),
      payload: preview,
      payloadIncomplete: payloadIncomplete,
      mocked: mocked,
    );
    var retainedSize = preview?.length ?? 0;
    if (_display case final display?) {
      final displayHeaders =
          event.headers.containsValue(CaptureSanitizer.redactedValue)
              ? display.headers(headers)
              : null;
      final revealed = hidden!.isNotEmpty;
      final displayPayload = !revealed &&
              (preview?.contains(CaptureSanitizer.redactedValue) ?? false)
          ? console
              ? display.consoleText(payload, onIncomplete: () {})
              : display.payload(payload, contentType, onIncomplete: () {})
          : null;
      if (displayHeaders != null || displayPayload != null || revealed) {
        _previews[event] = DisplayPreview(
          headers: displayHeaders,
          payload: displayPayload,
          hidden: hidden,
        );
        retainedSize += displayPayload?.length ?? 0;
        for (final item in hidden) {
          retainedSize += item.value.length;
        }
      }
    }
    if (_imageBytes(payload, contentType) case final image?) {
      _images[event] = image;
      retainedSize += image.length;
    }
    return (event, retainedSize);
  }

  NetworkTrace? _trace(NetworkTrace? trace) {
    if (trace == null) return null;
    final label = sanitizer.label(trace.label);
    return label == trace.label ? trace : NetworkTrace(trace.id, label);
  }

  // A route name can carry query values, which the screen does not need.
  String? _screen(String? name) {
    final screen = name?.split('?').first.trim();
    if (screen == null || screen.isEmpty) return null;
    return sanitizer
        .label(sanitizer.metadataOnly ? sanitizer.path(screen) : screen);
  }

  Uint8List? _imageBytes(Object? payload, String? contentType) {
    if (!capturePayloads ||
        payload is! Uint8List ||
        payload.isEmpty ||
        payload.length > _maxImageBytes ||
        maxPayloadBytes > 0 && payload.length > maxPayloadBytes) {
      return null;
    }
    final type = contentType?.trimLeft().toLowerCase() ?? '';
    return type.startsWith('image/') && !type.startsWith('image/svg')
        ? payload
        : null;
  }
}
