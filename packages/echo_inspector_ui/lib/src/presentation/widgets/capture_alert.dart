import 'dart:async';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';

import '../enums/echo_alerts.dart';
import '../inspector_theme.dart';
import '../models/pending_alert.dart';
import 'capture_alert_card.dart';

/// Shows the newest matching event for a few seconds at the top of the app.
class CaptureAlert extends StatefulWidget {
  const CaptureAlert({
    super.key,
    required this.inspector,
    required this.alerts,
    required this.isInspectorOpen,
    required this.onOpen,
  });

  static const duration = Duration(seconds: 4);

  final EchoNetworkInspector inspector;
  final EchoAlerts alerts;
  final bool Function() isInspectorOpen;
  final ValueChanged<NetworkEvent> onOpen;

  @override
  State<CaptureAlert> createState() => _CaptureAlertState();
}

class _CaptureAlertState extends State<CaptureAlert> {
  late final _pending = PendingAlert(widget.alerts);
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _watch();
  }

  @override
  void didUpdateWidget(CaptureAlert oldWidget) {
    super.didUpdateWidget(oldWidget);
    _pending.alerts = widget.alerts;
    if (widget.isInspectorOpen()) _clear();
    if (identical(oldWidget.inspector, widget.inspector)) return;
    oldWidget.inspector.removeListener(_check);
    _clear();
    _watch();
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.inspector.removeListener(_check);
    super.dispose();
  }

  void _watch() {
    // Traffic from before the app was visible needs no alert.
    _pending.skip(widget.inspector);
    widget.inspector.addListener(_check);
  }

  void _check() {
    if (widget.isInspectorOpen()) {
      _pending.skip(widget.inspector);
      if (_timer != null) setState(_clear);
      return;
    }
    if (!_pending.check(widget.inspector)) return;
    _timer?.cancel();
    _timer = Timer(CaptureAlert.duration, () => setState(_clear));
    setState(() {});
  }

  void _clear() {
    _timer?.cancel();
    _timer = null;
    _pending.clear();
  }

  @override
  Widget build(BuildContext context) {
    final entry = _pending.entry;
    if (entry == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Dismissible(
          key: ValueKey(entry.event.id),
          direction: DismissDirection.up,
          onDismissed: (_) => setState(_clear),
          child: InspectorTheme(
            child: Builder(
              builder: (context) => CaptureAlertCard(
                entry: entry,
                more: _pending.more,
                onTap: () {
                  setState(_clear);
                  widget.onOpen(entry.event);
                },
                onClose: () => setState(_clear),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
