import 'package:flutter/material.dart';

import 'demo_socket_feed.dart';

/// Displays a support chat and the other events on the same connection.
class SocketDemoPage extends StatefulWidget {
  const SocketDemoPage({super.key, required this.feed});

  final DemoSocketFeed feed;

  @override
  State<SocketDemoPage> createState() => _SocketDemoPageState();
}

class _SocketDemoPageState extends State<SocketDemoPage> {
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  void _send() {
    if (_message.text.trim().isEmpty || !widget.feed.connected) return;
    widget.feed.sendChat(_message.text);
    _message.clear();
  }

  @override
  Widget build(BuildContext context) {
    final feed = widget.feed;
    return Scaffold(
      appBar: AppBar(title: const Text('Store support')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: feed,
          builder: (context, _) => Column(
            children: [
              ListTile(
                title: Text(feed.status),
                subtitle: Text('Sent ${feed.sent} · Received ${feed.received}'),
                trailing: TextButton(
                  onPressed: feed.connected ? feed.send : feed.start,
                  child: Text(feed.connected ? 'Send sample event' : 'Connect'),
                ),
              ),
              if (feed.lastReceived case final event?)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child:
                      Text(event, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              const Divider(),
              Expanded(
                child: ListView(
                  reverse: true,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final message in feed.chat.reversed)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(message.text),
                        subtitle: Text(message.sent ? 'You' : 'Socket peer'),
                      ),
                    if (feed.chat.isEmpty)
                      const ListTile(
                          title: Text('Send a message to start the chat.')),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 72, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                        child: TextField(
                      controller: _message,
                      enabled: feed.connected,
                      maxLength: 200,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(labelText: 'Message'),
                    )),
                    IconButton(
                      tooltip: 'Send message',
                      onPressed: feed.connected ? _send : null,
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
