import 'package:flutter/material.dart';

import 'demo_socket_feed.dart';

/// Shows the live Flutter socket independently from the embedded web demo.
class SocketDemoPage extends StatelessWidget {
  const SocketDemoPage({super.key, required this.feed});

  final DemoSocketFeed feed;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Live socket')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: feed,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(feed.status, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text('The sample sends a synthetic event every 3 seconds.'),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Sent · ${feed.sent}'),
              subtitle: Text(feed.lastSent ?? 'Waiting for the first event'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Received · ${feed.received}'),
              subtitle: Text(feed.lastReceived ?? 'Waiting for a reply'),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton(
                onPressed: feed.connected ? feed.send : null,
                child: const Text('Send now'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
