final _token = RegExp(
  r'<!--[\s\S]*?-->|<!\[CDATA\[[\s\S]*?\]\]>|<\?[\s\S]*?\?>'
  r'|<!DOCTYPE[^\[>]*(?:\[[^\]]*\]\s*)?>'
  '|</([A-Za-z_][\\w.:-]*)\\s*>'
  '|<([A-Za-z_][\\w.:-]*)((?:\\s+[A-Za-z_:][\\w.:-]*\\s*=\\s*(?:"[^"<]*"|\'[^\'<]*\'))*)\\s*(/?)>'
  '|[^<]+',
);
final _attribute = RegExp('([A-Za-z_:][\\w.:-]*)\\s*=\\s*("[^"]*"|\'[^\']*\')');

/// Indents well-formed XML and masks elements and attributes by name.
///
/// Returns null for anything else, so loose markup stays under the free-text
/// policy. Comments and document types are left out because they cannot be
/// masked by name.
String? formatXml(
  String source, {
  required bool Function(String name) isSensitive,
  required String mask,
}) {
  final lines = <String>[];
  final open = <String>[];
  var position = 0;
  var hasRoot = false;
  int? hiddenDepth;
  // Text directly after an opening tag stays on its line when it closes there.
  var inline = false;

  String local(String name) => name.substring(name.indexOf(':') + 1);
  void line(String text) => lines.add('${'  ' * open.length}$text');

  for (final token in _token.allMatches(source)) {
    if (token.start != position) return null;
    position = token.end;
    final text = token[0]!;
    final closing = token[1];
    final opening = token[2];
    if (closing != null) {
      if (open.isEmpty || open.removeLast() != closing) return null;
      if (hiddenDepth != null) {
        if (open.length > hiddenDepth) continue;
        hiddenDepth = null;
      }
      if (inline) {
        lines.last += '</$closing>';
        inline = false;
      } else {
        line('</$closing>');
      }
    } else if (opening != null) {
      if (open.isEmpty && hasRoot) return null;
      hasRoot = true;
      final selfClosing = token[4] == '/';
      if (hiddenDepth == null) {
        final attributes = token[3]!
            .replaceAllMapped(
              _attribute,
              (match) => isSensitive(local(match[1]!))
                  ? '${match[1]}="$mask"'
                  : match[0]!,
            )
            .trim()
            .replaceAll(RegExp(r'\s*[\r\n]\s*'), ' ');
        inline = !selfClosing;
        line(
          '<$opening${attributes.isEmpty ? '' : ' $attributes'}'
          '${selfClosing ? '/' : ''}>',
        );
      }
      if (!selfClosing) {
        if (open.length >= 200) return null;
        if (hiddenDepth == null && isSensitive(local(opening))) {
          hiddenDepth = open.length;
          lines.last += mask;
        }
        open.add(opening);
      }
    } else if (text.startsWith('<?')) {
      if (text.startsWith('<?xml ') && lines.isEmpty) line(text);
    } else if (!text.startsWith('<!--') && !text.startsWith('<!DOCTYPE')) {
      final content = text.trim();
      if (content.isEmpty || content == '\uFEFF') continue;
      if (open.isEmpty) return null;
      if (hiddenDepth != null) continue;
      if (inline && !content.contains('\n')) {
        lines.last += content;
      } else {
        line(content);
        inline = false;
      }
    }
  }
  return position == source.length && hasRoot && open.isEmpty
      ? lines.join('\n')
      : null;
}
