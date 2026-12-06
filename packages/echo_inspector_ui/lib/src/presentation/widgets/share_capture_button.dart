import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus_platform_interface/package_info_data.dart';
import 'package:package_info_plus_platform_interface/package_info_platform_interface.dart';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:echo_inspector_core/diagnostics.dart';
import '../../infrastructure/capture_share.dart';
import '../enums/capture_share_action.dart';

class ShareCaptureButton extends StatefulWidget {
  const ShareCaptureButton({
    super.key,
    required this.events,
    required this.fileName,
    required this.label,
    this.jsonFileLabel = 'Share JSON file',
  });

  final List<NetworkEvent> Function() events;
  final String fileName;
  final String label;
  final String jsonFileLabel;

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
        ],
      );

  Future<void> _share(CaptureShareAction action) async {
    final events = widget.events();
    if (events.isEmpty) {
      _notify('Capture some traffic first');
      return;
    }

    final har = action == CaptureShareAction.harFile;
    final asFile = har ||
        action == CaptureShareAction.reportFile ||
        action == CaptureShareAction.jsonFile;
    final json = action == CaptureShareAction.json ||
        action == CaptureShareAction.jsonFile;
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    setState(() => _sharing = true);
    try {
      final content = switch (action) {
        CaptureShareAction.harFile => encodeEchoHar(events),
        CaptureShareAction.json ||
        CaptureShareAction.jsonFile =>
          encodeEchoTrace(events, pretty: true),
        _ => await _formatReport(events),
      };
      if (!mounted) return;
      final copied = har
          ? 'HAR copied'
          : json
              ? 'JSON copied'
              : 'Report copied';
      if (action == CaptureShareAction.copyReport || kIsWeb && !asFile) {
        await _copy(content, copied);
        return;
      }
      try {
        await shareEchoCapture(
          content,
          fileName: json
              ? widget.fileName
              : widget.fileName.replaceFirst(
                  RegExp(r'\.json$'),
                  har ? '.har' : '.txt',
                ),
          mimeType: json || har ? 'application/json' : 'text/plain',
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

  Future<String> _formatReport(List<NetworkEvent> events) async {
    PackageInfoData? app;
    try {
      // The registered plugin supplies metadata without importing its native exports.
      app = await PackageInfoPlatform.instance.getAll();
    } on Exception {
      // The report is also usable on hosts without package metadata.
    }
    return formatEchoCaptureReport(
      events,
      appName: app?.appName,
      packageName: app?.packageName,
      version: app?.version,
      buildNumber: app?.buildNumber,
    );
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
