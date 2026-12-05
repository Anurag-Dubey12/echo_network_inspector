import 'package:flutter/material.dart';

import '../../infrastructure/capture_file.dart';
import '../models/flow_run.dart';
import '../models/inspection_entry.dart';

class FlowPickerDialog extends StatefulWidget {
  const FlowPickerDialog({
    super.key,
    required this.baseline,
    required this.runs,
  });

  final FlowRun baseline;
  final List<FlowRun> runs;

  @override
  State<FlowPickerDialog> createState() => _FlowPickerDialogState();
}

class _FlowPickerDialogState extends State<FlowPickerDialog> {
  bool _opening = false;
  String? _error;
  List<FlowRun> _imported = const [];

  Future<void> _openJson() async {
    setState(() {
      _opening = true;
      _error = null;
    });
    try {
      final capture = await pickEchoCapture();
      if (!mounted || capture == null) return;
      final runs = buildFlowRuns(
        buildInspectionEntries(capture.events),
        capture.name,
      );
      if (runs.length == 1) {
        Navigator.pop(context, runs.single);
      } else {
        setState(() {
          _imported = runs;
          if (runs.isEmpty) {
            _error = 'This capture has no flows with HTTP requests.';
          }
        });
      }
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Exception {
      if (mounted) setState(() => _error = 'Could not read the capture file.');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final runs = [..._imported, ...widget.runs];
    return AlertDialog(
      title: const Text('Compare flows'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Before: ${widget.baseline.title}'),
              if (runs.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text('Run another flow or open a saved JSON capture.'),
                ),
              for (final run in runs)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(run.title),
                  subtitle: Text(run.description),
                  onTap: _opening ? null : () => Navigator.pop(context, run),
                ),
              if (_error case final error?)
                Text(error,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _opening ? null : _openJson,
          child: Text(_opening ? 'Opening…' : 'Open JSON capture'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
