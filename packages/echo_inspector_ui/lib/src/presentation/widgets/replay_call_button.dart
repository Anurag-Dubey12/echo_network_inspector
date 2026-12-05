import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';

/// Runs an explicitly configured replay transport from live call details.
class ReplayCallButton extends StatefulWidget {
  const ReplayCallButton({
    super.key,
    required this.inspector,
    required this.request,
  });

  final EchoNetworkInspector inspector;
  final NetworkEvent request;

  @override
  State<ReplayCallButton> createState() => _ReplayCallButtonState();
}

class _ReplayCallButtonState extends State<ReplayCallButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => TextButton.icon(
        icon: const Icon(Icons.replay),
        label: Text(_busy ? 'Sending…' : 'Send again'),
        onPressed: _busy ? null : _send,
      );

  Future<void> _send() async {
    final replay = widget.inspector.prepareReplay(widget.request);
    if (replay == null) return;
    setState(() => _busy = true);
    try {
      if (replay.canHaveSideEffects) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Send this request again?'),
            content: Text(
              '${replay.method} ${replay.uri.path}\n\nSending it again can repeat changes on the server.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Send again'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      }
      await widget.inspector.replay(widget.request);
      if (mounted) _notify('Request sent');
    } on Exception {
      if (mounted) _notify('Replay did not complete');
    } on StateError {
      if (mounted) _notify('This request is no longer available for replay');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _notify(String message) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(message)));
  }
}
