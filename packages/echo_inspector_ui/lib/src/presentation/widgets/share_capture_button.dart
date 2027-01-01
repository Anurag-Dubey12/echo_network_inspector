import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:echo_inspector_core/adapter_support.dart' show runOnEvents;
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_core/diagnostics.dart';
import '../../infrastructure/capture_report.dart';
import '../../infrastructure/capture_share.dart';
import '../enums/capture_share_action.dart';

String _encodePretty(List<NetworkEvent> events) =>
    encodeEchoTrace(events, pretty: true);

class ShareCaptureButton extends StatefulWidget {
  const ShareCaptureButton({
    super.key,
    required this.events,
    required this.fileName,
    required this.label,
    this.jsonFileLabel = 'Share JSON file',
    this.onOpenCapture,
    this.onReportBug,
  });

  final List<NetworkEvent> Function() events;
  final String fileName;
  final String label;
  final String jsonFileLabel;
  final Future<void> Function()? onOpenCapture;
  final Future<void> Function()? onReportBug;

  @override
  State<ShareCaptureButton> createState() => _ShareCaptureButtonState();
}

class _ShareCaptureButtonState extends State<ShareCaptureButton> {
  bool _sharing = false;

  @override
  Widget build(BuildContext context) => PopupMenuButton<CaptureShareAction>(
        tooltip: widget.label,
        enabled: !_sharing,
        onSelected: _share,
        icon: DecoratedBox(
          decoration: ShapeDecoration(
            color: Theme.of(context).colorScheme.secondaryContainer,
            shape: const CircleBorder(),
          ),
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Icon(
              Icons.ios_share_rounded,
              size: 18,
              color: Theme.of(context).colorScheme.onSecondaryContainer,
            ),
          ),
        ),
        itemBuilder: (_) => [
          if (widget.onReportBug != null)
            const PopupMenuItem(
              value: CaptureShareAction.bugReport,
              child: Text('Report a bug (.html)'),
            ),
          const PopupMenuItem(
            value: CaptureShareAction.report,
            child: Text('Share report'),
          ),
          const PopupMenuItem(
            value: CaptureShareAction.reportFile,
            child: Text('Share report file (.txt)'),
          ),
          const PopupMenuItem(
            value: CaptureShareAction.copyReport,
            child: Text('Copy report'),
          ),
          if (widget.onOpenCapture != null)
            const PopupMenuItem(
              value: CaptureShareAction.openCapture,
              child: Text('Open capture'),
            ),
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: CaptureShareAction.json,
            child: Text('Share JSON text'),
          ),
          PopupMenuItem(
            value: CaptureShareAction.jsonFile,
            child: Text(widget.jsonFileLabel),
          ),
          const PopupMenuItem(
            value: CaptureShareAction.harFile,
            child: Text('Share HTTP archive (.har)'),
          ),
          const PopupMenuItem(
            value: CaptureShareAction.postmanFile,
            child: Text('Share Postman collection (.json)'),
          ),
          const PopupMenuItem(
            value: CaptureShareAction.testFile,
            child: Text('Share Flutter test (.dart)'),
          ),
        ],
      );

  Future<void> _share(CaptureShareAction action) async {
    if (action == CaptureShareAction.openCapture) {
      await widget.onOpenCapture?.call();
      return;
    }
    if (action == CaptureShareAction.bugReport) {
      await widget.onReportBug?.call();
      return;
    }
    final events = widget.events();
    if (events.isEmpty) {
      _notify('Capture some traffic first');
      return;
    }

    final (asFile, copied, extension, mimeType) = switch (action) {
      CaptureShareAction.harFile => (
          true,
          'HAR copied',
          '.har',
          'application/json'
        ),
      CaptureShareAction.postmanFile => (
          true,
          'Postman collection copied',
          '.postman_collection.json',
          'application/json'
        ),
      CaptureShareAction.testFile => (
          true,
          'Test copied',
          '_test.dart',
          'text/plain'
        ),
      CaptureShareAction.json || CaptureShareAction.jsonFile => (
          action == CaptureShareAction.jsonFile,
          'JSON copied',
          '.json',
          'application/json'
        ),
      _ => (
          action == CaptureShareAction.reportFile,
          'Report copied',
          '.txt',
          'text/plain'
        ),
    };
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    setState(() => _sharing = true);
    try {
      final content = switch (action) {
        CaptureShareAction.harFile => await runOnEvents(encodeEchoHar, events),
        CaptureShareAction.postmanFile =>
          await runOnEvents(encodeEchoPostman, events),
        CaptureShareAction.testFile =>
          await runOnEvents(encodeEchoFlowTest, events),
        CaptureShareAction.json ||
        CaptureShareAction.jsonFile =>
          await runOnEvents(_encodePretty, events),
        _ => await buildCaptureReport(events),
      };
      if (!mounted) return;
      if (action == CaptureShareAction.copyReport || kIsWeb && !asFile) {
        await _copy(content, copied);
        return;
      }
      try {
        await shareEchoCapture(
          content,
          fileName: widget.fileName.replaceFirst(RegExp(r'\.json$'), extension),
          mimeType: mimeType,
          asFile: asFile,
          origin: origin,
        );
      } on UnsupportedError {
        await _copy(content, copied);
      } on MissingPluginException {
        await _copy(content, copied);
      }
    } on FormatException catch (error) {
      _notify(error.message);
    } on PlatformException {
      _notify('Could not share the capture');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _copy(String content, String message) async {
    try {
      await Clipboard.setData(ClipboardData(text: content));
      _notify(message);
    } on PlatformException {
      _notify('Could not copy the capture');
    }
  }

  void _notify(String message) {
    if (mounted) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(message)));
    }
  }
}
