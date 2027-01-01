import '../domain/network_event.dart';
import 'json_preview.dart';

/// Real values for a live detail screen, kept apart from the saved event.
final class DisplayPreview {
  DisplayPreview({this.headers, String? payload, List<HiddenJson>? hidden})
      : _payload = payload,
        _hidden = hidden ?? const [];

  final Map<String, String>? headers;
  String? _payload;
  List<HiddenJson> _hidden;

  /// Most calls are never opened, so the full text is built on first use.
  String? payloadFor(NetworkEvent event) {
    if (_hidden.isNotEmpty) {
      _payload = revealJson(event.payload!, _hidden);
      _hidden = const [];
    }
    return _payload;
  }
}
