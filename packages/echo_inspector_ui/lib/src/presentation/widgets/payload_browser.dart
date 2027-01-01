import 'dart:convert';

import 'package:flutter/material.dart';

/// Lazily lays out a payload inside the detail tab's scroll view.
class PayloadBrowser extends StatefulWidget {
  const PayloadBrowser(
      {super.key, required this.payload, this.onCopy, this.onCopyBody});

  final String payload;
  final VoidCallback? onCopy;
  final VoidCallback? onCopyBody;

  @override
  State<PayloadBrowser> createState() => _PayloadBrowserState();
}

class _PayloadBrowserState extends State<PayloadBrowser> {
  static const _chunkLength = 2048;
  static const _lineBreakLookback = 256;
  late String _text = _formatPayload(widget.payload);

  @override
  void didUpdateWidget(PayloadBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.payload != widget.payload) {
      _text = _formatPayload(widget.payload);
    }
  }

  int _boundary(int offset) {
    if (offset >= _text.length) return _text.length;
    if (offset == 0) return 0;

    // Prefer nearby line endings without scanning the whole body on open.
    final minimum = offset - _lineBreakLookback;
    for (var index = offset - 1; index >= minimum; index--) {
      if (_text.codeUnitAt(index) == 0x0a) return index + 1;
    }

    // Keep surrogate pairs and CRLF line endings together.
    final unit = _text.codeUnitAt(offset);
    if ((unit >= 0xdc00 && unit <= 0xdfff) ||
        (unit == 0x0a && _text.codeUnitAt(offset - 1) == 0x0d)) {
      return offset - 1;
    }
    return offset;
  }

  @override
  Widget build(BuildContext context) {
    final copy = widget.onCopy;
    final headerCount = copy == null ? 0 : 1;
    final chunks = (_text.length + _chunkLength - 1) ~/ _chunkLength;
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (copy != null && index == 0) {
            return Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.onCopyBody case final copyBody?)
                    TextButton(
                      onPressed: copyBody,
                      child: const Text('Copy body'),
                    ),
                  IconButton(
                    tooltip: 'Copy payload report',
                    onPressed: copy,
                    icon: const Icon(Icons.content_copy, size: 19),
                  ),
                ],
              ),
            );
          }
          final chunk = index - headerCount;
          final start = _boundary(chunk * _chunkLength);
          final end = _boundary((chunk + 1) * _chunkLength);
          // Flutter lays out a trailing newline as an extra empty line.
          // The next chunk already starts on that line.
          final endOfText =
              end < _text.length && _text.codeUnitAt(end - 1) == 0x0a
                  ? end - (_text.codeUnitAt(end - 2) == 0x0d ? 2 : 1)
                  : end;
          return SelectableText(
            _text.substring(start, endOfText),
            style: const TextStyle(fontFamily: 'monospace', height: 1.5),
          );
        },
        childCount: chunks + headerCount,
      ),
    );
  }

  String _formatPayload(String payload) {
    if (payload.length > 16000) return payload;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map || decoded is List) {
        return const JsonEncoder.withIndent('  ').convert(decoded);
      }
    } on FormatException {
      // Text and capture notices are displayed as stored.
    }
    return payload;
  }
}
