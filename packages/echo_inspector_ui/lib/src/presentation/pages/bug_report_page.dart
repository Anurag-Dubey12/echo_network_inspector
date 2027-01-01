import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../infrastructure/app_screenshot.dart';
import '../../infrastructure/capture_report.dart';
import '../../infrastructure/capture_share.dart';
import '../../infrastructure/device_details.dart';
import '../inspector_theme.dart';
import '../models/bug_report.dart';

Future<void> openBugReport(
  NavigatorState navigator,
  EchoNetworkInspector inspector,
) =>
    navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => InspectorTheme(
          child: BugReportPage(inspector: inspector),
        ),
      ),
    );

/// Collects notes and shares one file that a developer can open.
class BugReportPage extends StatefulWidget {
  const BugReportPage({super.key, required this.inspector});

  final EchoNetworkInspector inspector;

  @override
  State<BugReportPage> createState() => _BugReportPageState();
}

class _BugReportPageState extends State<BugReportPage> {
  final _notes = TextEditingController();
  Uint8List? _screenshot;
  bool _includeScreenshot = true;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _loadScreenshot();
  }

  Future<void> _loadScreenshot() async {
    final image = await lastAppScreen(widget.inspector);
    if (mounted) setState(() => _screenshot = image);
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Bug report')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              TextField(
                controller: _notes,
                minLines: 3,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: 'What happened?',
                  hintText: 'Steps, what you expected, and what you saw',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'The report is one HTML file with the calls, logs, and device details. Known secrets are hidden.',
              ),
              if (_screenshot case final image?) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Include the screen'),
                  subtitle:
                      const Text('Check that it shows nothing private first.'),
                  value: _includeScreenshot,
                  onChanged: (include) =>
                      setState(() => _includeScreenshot = include),
                ),
                if (_includeScreenshot)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: Image.memory(image, semanticLabel: 'App screen'),
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _sharing ? null : () => _share(context),
                icon: const Icon(Icons.ios_share_rounded, size: 18),
                label: const Text('Share report'),
              ),
            ],
          ),
        ),
      );

  Future<void> _share(BuildContext context) async {
    final device = deviceDetails(context);
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    setState(() => _sharing = true);
    String? problem;
    try {
      final report = await buildBugReport(
        widget.inspector.events,
        notes: _notes.text.trim(),
        details: {...await appDetails(), ...device},
        screenshot: _includeScreenshot ? _screenshot : null,
      );
      await shareEchoCapture(
        report,
        fileName: 'echo-bug-report.html',
        mimeType: 'text/html',
        asFile: true,
        origin: origin,
      );
    } on FormatException catch (error) {
      problem = error.message;
    } on PlatformException {
      problem = 'Could not share the report';
    } on MissingPluginException {
      problem = 'Sharing files is not available on this platform';
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
    if (problem != null && context.mounted) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(problem)));
    }
  }
}
