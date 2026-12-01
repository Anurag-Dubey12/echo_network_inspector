import '../../../core.dart';

/// An HTTP exchange or a single stream and console event in the inspector.
final class InspectionEntry {
  const InspectionEntry(this.event, {this.request});

  final NetworkEvent event;
  final NetworkEvent? request;

  bool get isHttp => event.isHttpExchange;
  bool get pending => isHttp && event.phase == NetworkPhase.request;
  bool get failed =>
      event.phase == NetworkPhase.error || (event.statusCode ?? 0) >= 400;
  NetworkEvent? get result => isHttp && !pending ? event : null;
  NetworkEvent? get sent => request ?? (pending ? event : null);
  DateTime get start =>
      request?.time ??
      (event.elapsed == null
          ? event.time
          : event.time.subtract(event.elapsed!));
  Duration? get duration => event.elapsed;
  int get session => event.session;
  NetworkTrace? get trace => event.trace ?? request?.trace;
  Uri? get uri => Uri.tryParse(event.url ?? request?.url ?? '');
  String get path {
    final value = uri?.path;
    if (value == null || value.isEmpty) {
      return uri?.hasAuthority == true ? '/' : '';
    }
    return value;
  }

  String get title => path.isEmpty ? event.label : path;
  String get origin => uri?.host ?? '';

  bool? get usesTls => switch (uri?.scheme) {
    'https' || 'wss' => true,
    'http' || 'ws' => false,
    _ => null,
  };
}

String? capturedHeader(NetworkEvent? event, String name) {
  for (final header
      in event?.headers.entries ?? const <MapEntry<String, String>>[]) {
    if (header.key.toLowerCase() == name) return header.value;
  }
  return null;
}

/// Uses the observed body length, or the declared length when available.
String? capturedBodySize(NetworkEvent? event) {
  final size =
      event?.bodyBytes ??
      int.tryParse(capturedHeader(event, 'content-length') ?? '');
  if (size == null || size < 0) return null;
  if (size < 1024) return '$size B';
  if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KiB';
  return '${(size / (1024 * 1024)).toStringAsFixed(1)} MiB';
}

List<InspectionEntry> buildInspectionEntries(List<NetworkEvent> events) {
  final entries = <InspectionEntry>[];
  final pending = <int, int>{};
  for (final event in events) {
    if (event.isHttpExchange) {
      if (event.phase == NetworkPhase.request) {
        pending[event.session] = entries.length;
      } else if (pending.remove(event.session) case final index?) {
        entries[index] = InspectionEntry(event, request: entries[index].event);
        continue;
      }
    }
    entries.add(InspectionEntry(event));
  }
  return entries;
}

String phaseLabel(NetworkPhase phase) => switch (phase) {
  NetworkPhase.request => 'Request',
  NetworkPhase.response => 'Response',
  NetworkPhase.connecting => 'Connecting',
  NetworkPhase.opened => 'Opened',
  NetworkPhase.sent => 'Sent',
  NetworkPhase.received => 'Received',
  NetworkPhase.closed => 'Closed',
  NetworkPhase.error => 'Error',
  NetworkPhase.console => 'Console',
};

String eventTime(DateTime time) => time.toIso8601String().substring(11, 23);

String durationLabel(Duration value) => value.inMilliseconds < 1000
    ? '${value.inMilliseconds} ms'
    : '${(value.inMilliseconds / 1000).toStringAsFixed(2)} s';
