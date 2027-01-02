import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';

/// Sends a message to the app as if the WebSocket server had sent it.
Future<void> showSocketMessageDialog(
  BuildContext context,
  EchoSockets sockets,
  EchoSocketConnection connection, {
  String initialText = '',
}) async {
  final message = await showDialog<String>(
    context: context,
    builder: (_) => _SocketMessageDialog(connection.url, initialText),
  );
  if (message == null || !context.mounted) return;
  final open = sockets.connections.contains(connection);
  if (open) connection.receive(message);
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      content: Text(open
          ? 'Message delivered to the app'
          : 'This connection is already closed'),
    ),
  );
}

class _SocketMessageDialog extends StatefulWidget {
  const _SocketMessageDialog(this.url, this.initialText);

  final String url;
  final String initialText;

  @override
  State<_SocketMessageDialog> createState() => _SocketMessageDialogState();
}

class _SocketMessageDialogState extends State<_SocketMessageDialog> {
  late final _message = TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Send a message to the app'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'The app receives it from ${widget.url}. The server does not see it.'),
              const SizedBox(height: 12),
              TextField(
                controller: _message,
                autofocus: true,
                minLines: 3,
                maxLines: 10,
                decoration: const InputDecoration(
                  labelText: 'Message',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _message.text),
            child: const Text('Send'),
          ),
        ],
      );
}
