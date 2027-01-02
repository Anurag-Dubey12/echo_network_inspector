import 'package:flutter/material.dart';

import '../widgets/inspector_dialog.dart';

/// Asks for an optional note. Returns null when the person cancels.
Future<String?> showPinNoteDialog(BuildContext context, {String note = ''}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _PinNoteDialog(note),
    );

class _PinNoteDialog extends StatefulWidget {
  const _PinNoteDialog(this.note);

  final String note;

  @override
  State<_PinNoteDialog> createState() => _PinNoteDialogState();
}

class _PinNoteDialogState extends State<_PinNoteDialog> {
  late final _note = TextEditingController(text: widget.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InspectorDialog(
        title: 'Pin this entry',
        icon: Icons.push_pin_outlined,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'It stays when traffic is cleared. The note is shared with the capture as you write it.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              autofocus: true,
              minLines: 1,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _note.text),
            child: const Text('Pin'),
          ),
        ],
      );
}
