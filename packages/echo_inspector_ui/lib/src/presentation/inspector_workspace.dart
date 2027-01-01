import 'package:flutter/material.dart';

import 'package:echo_inspector_core/echo_inspector_core.dart';
import '../infrastructure/capture_file.dart';
import 'dialogs/clear_traffic_dialog.dart';
import 'dialogs/flow_picker_dialog.dart';
import 'dialogs/search_help_dialog.dart';
import 'enums/inspector_panel.dart';
import 'enums/timeline_selection.dart';
import 'inspector_theme.dart';
import 'models/activity_query.dart';
import 'models/flow_run.dart';
import 'models/inspection_entry.dart';
import 'models/remote_capture.dart';
import 'models/unseen_failures.dart';
import 'pages/compare_calls_page.dart';
import 'pages/compare_flows_page.dart';
import 'pages/entry_details_page.dart';
import 'pages/paused_call_page.dart';
import 'pages/simulation_page.dart';
import 'widgets/entry_tile.dart';
import 'widgets/capture_statistics.dart';
import 'widgets/capture_waterfall.dart';
import 'widgets/quick_filters.dart';
import 'widgets/share_capture_button.dart';

/// Shares the inspection UI between a live recorder and a read-only snapshot.
class InspectorWorkspace extends StatefulWidget {
  const InspectorWorkspace.live(
    EchoNetworkInspector live, {
    super.key,
    this.selectedPanel,
    this.initialFlow,
  })  : inspector = live,
        snapshot = null,
        fileName = null,
        remote = null,
        liveComparisonSource = null;

  /// Follows a capture in another process.
  const InspectorWorkspace.remote(RemoteCapture capture, {super.key})
      : remote = capture,
        inspector = null,
        snapshot = null,
        fileName = null,
        selectedPanel = null,
        initialFlow = null,
        liveComparisonSource = null;

  const InspectorWorkspace.snapshot(
    List<NetworkEvent> events,
    String name, {
    super.key,
    this.initialFlow,
    this.liveComparisonSource,
  })  : inspector = null,
        snapshot = events,
        fileName = name,
        remote = null,
        selectedPanel = null;

  final EchoNetworkInspector? inspector;
  final RemoteCapture? remote;
  final List<NetworkEvent>? snapshot;
  final String? fileName;
  final ValueNotifier<InspectorPanel>? selectedPanel;
  final NetworkTrace? initialFlow;
  final EchoNetworkInspector? liveComparisonSource;

  @override
  State<InspectorWorkspace> createState() => _InspectorWorkspaceState();
}

class _InspectorWorkspaceState extends State<InspectorWorkspace>
    with SingleTickerProviderStateMixin {
  final _search = TextEditingController();
  var _matchesQuery = compileActivityQuery('');
  late final _tabs = TabController(
    length: InspectorPanel.values.length,
    initialIndex:
        widget.selectedPanel?.value.index ?? InspectorPanel.traffic.index,
    vsync: this,
  )..addListener(_updatePanel);

  InspectorPanel get _panel => InspectorPanel.values[_tabs.index];

  InspectionEntry? _comparison;
  late NetworkTrace? _flow = widget.initialFlow;
  bool _openingCapture = false;
  late final _snapshotEntries = buildInspectionEntries(widget.snapshot!);

  List<NetworkEvent>? _builtFrom;
  List<InspectionEntry> _liveEntries = const [];

  /// Typing and panel changes reuse the rows until new traffic arrives.
  List<InspectionEntry> _entriesFor(List<NetworkEvent> events) {
    if (!identical(events, _builtFrom)) {
      _builtFrom = events;
      _liveEntries = buildInspectionEntries(events);
    }
    return _liveEntries;
  }

  List<NetworkEvent> get _events =>
      widget.snapshot ?? widget.remote?.events ?? widget.inspector!.events;

  @override
  void initState() {
    super.initState();
    if (widget.inspector case final live?) {
      UnseenFailures.of(live).markSeen(live);
    }
    widget.selectedPanel?.addListener(_selectPanel);
  }

  @override
  void didUpdateWidget(covariant InspectorWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedPanel != widget.selectedPanel) {
      oldWidget.selectedPanel?.removeListener(_selectPanel);
      widget.selectedPanel?.addListener(_selectPanel);
      _selectPanel();
    }
  }

  void _selectPanel() {
    if (widget.selectedPanel?.value case final panel?) {
      _tabs.index = panel.index;
    }
  }

  void _updatePanel() {
    widget.selectedPanel?.value = _panel;
    setState(() {});
  }

  @override
  void dispose() {
    widget.selectedPanel?.removeListener(_selectPanel);
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InspectorTheme(
        child: Builder(builder: _buildInspector),
      );

  Widget _buildInspector(BuildContext context) {
    final inspector = widget.inspector;
    final remote = widget.remote;
    final liveSource = widget.liveComparisonSource;
    final theme = Theme.of(context);
    final flow = _flow;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 2,
        title: Text(
            widget.snapshot != null ? 'Imported capture' : 'ECHO Inspector'),
        actions: [
          ShareCaptureButton(
            label: flow == null ? 'Share capture' : 'Share this flow',
            fileName: flow == null
                ? 'echo-capture.json'
                : 'echo-flow-${flow.id}.json',
            jsonFileLabel:
                flow == null ? 'Share JSON file' : 'Share this flow (.json)',
            onOpenCapture:
                inspector == null || _openingCapture ? null : _openCapture,
            events: () => flow == null
                ? _events
                : _events.where((event) => event.trace?.id == flow.id).toList(),
          ),
          if (widget.snapshot != null && liveSource != null)
            IconButton(
              tooltip: 'Use as server',
              onPressed: () => serveCapture(
                context,
                liveSource,
                flow == null
                    ? _events
                    : _events
                        .where((event) => event.trace?.id == flow.id)
                        .toList(),
                widget.fileName ?? 'Capture',
              ),
              icon: const Icon(Icons.dns_outlined),
            ),
          if (remote != null)
            IconButton(
              tooltip: 'Clear traffic',
              onPressed: () async {
                if (await showClearTrafficDialog(context)) {
                  await remote.onClear();
                }
              },
              icon: const Icon(Icons.delete_outline),
            ),
          if (inspector != null) ...[
            ListenableBuilder(
              listenable:
                  Listenable.merge([inspector.mocks, inspector.breakpoints]),
              builder: (context, _) {
                final active = activeSimulations(inspector);
                return IconButton(
                  tooltip:
                      active == 0 ? 'Simulate' : 'Simulate ($active active)',
                  onPressed: () => openSimulation(context, inspector),
                  icon: Badge(
                    isLabelVisible: active > 0,
                    label: Text('$active'),
                    child: const Icon(Icons.theater_comedy_outlined),
                  ),
                );
              },
            ),
            IconButton(
              tooltip: 'Clear traffic',
              onPressed: () => _confirmClear(context, inspector),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1050),
            child: ListenableBuilder(
              listenable: Listenable.merge(
                [inspector, inspector?.breakpoints, remote],
              ),
              builder: (context, _) {
                final entries = widget.snapshot != null
                    ? _snapshotEntries
                    : _entriesFor(_events);
                final paused = inspector?.breakpoints.paused ?? const [];
                final all = flow == null
                    ? entries
                    : entries
                        .where((entry) => entry.trace?.id == flow.id)
                        .toList();
                // The launcher can clear this capture while the workspace is open.
                final selection = _comparison;
                final comparison = selection != null &&
                        all.any((entry) => entry.event.id == selection.event.id)
                    ? selection
                    : null;
                final visible = all
                    .where(
                      (row) =>
                          (comparison == null ||
                              !row.pending &&
                                  row.event.id != comparison.event.id) &&
                          _matchesQuery(row),
                    )
                    .toList();
                final failures = all.where((row) => row.failed).length;
                final logs = all.where((row) => row.isLog).length;
                final traffic = all.length - logs;
                final pending = all.where((row) => row.pending).length;
                final dropped =
                    inspector?.droppedEntries ?? remote?.dropped ?? 0;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (paused.isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.pause_circle_outline),
                        title: Text(
                          '${paused.length} ${paused.length == 1 ? 'call is' : 'calls are'} paused',
                        ),
                        trailing: TextButton(
                          onPressed: () => openPausedCall(
                            context,
                            inspector!.breakpoints,
                            paused.first,
                          ),
                          child: const Text('Review'),
                        ),
                      ),
                    if (widget.fileName case final name?)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 7, 16, 9),
                      child: Text(
                        '$traffic ${traffic == 1 ? 'entry' : 'entries'}   ·   $pending ${widget.snapshot != null ? 'pending at capture' : 'in flight'}   ·   $failures ${failures == 1 ? 'error' : 'errors'}'
                        '${logs == 0 ? '' : '   ·   $logs ${logs == 1 ? 'log' : 'logs'}'}'
                        '${dropped == 0 ? '' : '   ·   $dropped dropped'}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 9),
                      child: TextField(
                        controller: _search,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: inspectorSurfaceLow(context),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          prefixIcon: const Icon(Icons.search, size: 20),
                          hintText: 'Search traffic',
                          suffixIcon: IconButton(
                            tooltip: _search.text.isEmpty
                                ? 'Search syntax'
                                : 'Clear search',
                            onPressed: _search.text.isEmpty
                                ? () => showSearchHelpDialog(context)
                                : _resetSearch,
                            icon: Icon(
                              _search.text.isEmpty
                                  ? Icons.help_outline
                                  : Icons.close,
                            ),
                          ),
                        ),
                        onChanged: (value) => setState(
                          () => _matchesQuery = compileActivityQuery(value),
                        ),
                      ),
                    ),
                    // Statistics needs the height, and the query stays visible.
                    if (_panel != InspectorPanel.statistics)
                      QuickFilters(
                        search: _search,
                        onChanged: (value) => setState(
                          () => _matchesQuery = compileActivityQuery(value),
                        ),
                      ),
                    if (flow != null)
                      _scopeBanner(
                        'Flow: ${flow.label} · run ${flow.id}',
                        Icons.close,
                        () => setState(() {
                          _flow = null;
                          _comparison = null;
                        }),
                        tooltip: 'Show all traffic',
                        action: TextButton(
                          onPressed: all.any((entry) => entry.isHttp)
                              ? () => _compareFlows(flow)
                              : null,
                          child: const Text('Compare flows'),
                        ),
                      ),
                    TabBar(
                      controller: _tabs,
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      tabs: const [
                        Tab(text: 'Traffic'),
                        Tab(text: 'Waterfall'),
                        Tab(text: 'Statistics'),
                      ],
                    ),
                    if (comparison != null)
                      _scopeBanner(
                        'Choose another entry · ${comparison.title}',
                        Icons.close,
                        () => setState(() => _comparison = null),
                      ),
                    const SizedBox(height: 6),
                    Expanded(child: _content(visible, all.isEmpty, comparison)),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openCapture() async {
    setState(() => _openingCapture = true);
    try {
      final capture = await pickEchoCapture();
      if (!mounted || capture == null) return;
      // A separate route keeps file IDs, filters, and selection local to the
      // snapshot while the live recorder continues on the previous route.
      final flow = capture.events.firstOrNull?.trace;
      final singleFlow = flow != null &&
          capture.events.every((event) => event.trace?.id == flow.id);
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => InspectorWorkspace.snapshot(
            capture.events,
            capture.name,
            initialFlow: singleFlow ? flow : null,
            liveComparisonSource: widget.inspector,
          ),
        ),
      );
    } on FormatException catch (error) {
      _showOpenError(error.message);
    } on Exception {
      _showOpenError('Could not read the selected capture file.');
    } finally {
      if (mounted) setState(() => _openingCapture = false);
    }
  }

  Future<void> _compareFlows(NetworkTrace flow) async {
    final currentRuns = buildFlowRuns(
      widget.snapshot == null
          ? buildInspectionEntries(_events)
          : _snapshotEntries,
      widget.fileName ?? 'Live capture',
    );
    final baseline =
        currentRuns.where((run) => run.trace.id == flow.id).firstOrNull;
    if (baseline == null) return;

    final live = widget.liveComparisonSource;
    final candidate = await showDialog<FlowRun>(
      context: context,
      builder: (_) => FlowPickerDialog(
        baseline: baseline,
        runs: [
          ...currentRuns.where((run) => run.trace.id != flow.id),
          if (live != null)
            ...buildFlowRuns(
                buildInspectionEntries(live.events), 'Live capture'),
        ],
      ),
    );
    if (!mounted || candidate == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => InspectorTheme(
          child: CompareFlowsPage(before: baseline, after: candidate),
        ),
      ),
    );
  }

  void _showOpenError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _confirmClear(
    BuildContext context,
    EchoNetworkInspector inspector,
  ) async {
    if (!await showClearTrafficDialog(context) || !mounted) return;
    setState(() => _comparison = null);
    inspector.clear();
  }

  Widget _scopeBanner(
    String label,
    IconData icon,
    VoidCallback clear, {
    String tooltip = 'Clear selection',
    Widget? action,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            if (action != null) action,
            IconButton(
              tooltip: tooltip,
              onPressed: clear,
              icon: Icon(icon),
            ),
          ],
        ),
      );
  Widget _content(
    List<InspectionEntry> entries,
    bool empty,
    InspectionEntry? comparison,
  ) {
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            widget.inspector?.isCapturing == false
                ? 'Capture is disabled'
                : _flow != null && empty
                    ? 'No retained entries for this flow'
                    : empty
                        ? widget.snapshot == null
                            ? 'No network activity captured'
                            : 'This capture contains no events'
                        : 'No entries match this search',
          ),
        ),
      );
    }
    return switch (_panel) {
      InspectorPanel.traffic => ListView.separated(
          padding: const EdgeInsets.only(bottom: 80),
          itemCount: entries.length,
          separatorBuilder: (context, index) =>
              const Divider(height: 1, indent: 16, endIndent: 16),
          itemBuilder: (context, index) {
            final entry = entries[entries.length - 1 - index];
            return EntryTile(
                entry: entry, onTap: () => _open(entry, comparison));
          },
        ),
      InspectorPanel.waterfall => CaptureWaterfall(
          entries: entries,
          onTap: (entry) => _open(entry, comparison),
        ),
      InspectorPanel.statistics => CaptureStatistics(
          entries: entries,
          onOpen: (entry) => _open(entry, comparison),
        ),
    };
  }

  Future<void> _open(InspectionEntry entry, InspectionEntry? comparison) async {
    if (comparison != null) {
      setState(() => _comparison = null);
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) => InspectorTheme(
            child: CompareCallsPage(before: comparison, after: entry),
          ),
        ),
      );
      return;
    }
    var current = entry;
    List<NetworkEvent> sessionEvents() =>
        _events.where((event) => event.session == entry.session).toList();

    final selection = await Navigator.of(context).push<TimelineSelection>(
      MaterialPageRoute(
        builder: (context) => InspectorTheme(
          child: ListenableBuilder(
            listenable: Listenable.merge([widget.inspector, widget.remote]),
            builder: (context, _) {
              if (current.isHttp && widget.snapshot == null) {
                current = refreshHttpDetails(current, sessionEvents());
              }
              return EntryDetailsPage(
                entry: current,
                sessionEvents: sessionEvents,
                inspector: widget.inspector,
              );
            },
          ),
        ),
      ),
    );
    if (!mounted || selection == null) return;
    _search.clear();
    _tabs.index = InspectorPanel.traffic.index;
    setState(() {
      _matchesQuery = compileActivityQuery('');
      switch (selection) {
        case TimelineSelection.compare:
          _comparison = current;
        case TimelineSelection.flow:
          _flow = current.trace;
          _comparison = null;
      }
    });
  }

  void _resetSearch() {
    _search.clear();
    setState(() => _matchesQuery = compileActivityQuery(''));
  }
}
