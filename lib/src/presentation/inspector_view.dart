import 'package:flutter/material.dart';

import '../../core.dart';
import 'enums/inspector_panel.dart';
import 'enums/timeline_selection.dart';
import 'inspector_theme.dart';
import 'models/activity_query.dart';
import 'models/inspection_entry.dart';
import 'pages/compare_calls_page.dart';
import 'pages/entry_details_page.dart';
import 'widgets/entry_tile.dart';
import 'widgets/inspection_overview.dart';
import 'widgets/share_capture_button.dart';

/// Opens the inspector on the current navigator.
Future<void> showEchoNetworkInspector(
  BuildContext context,
  EchoNetworkInspector inspector,
) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => EchoNetworkInspectorView(inspector: inspector),
  ),
);

/// Live, filterable view of the inspector's sanitized capture history.
class EchoNetworkInspectorView extends StatefulWidget {
  const EchoNetworkInspectorView({super.key, required this.inspector});

  final EchoNetworkInspector inspector;

  @override
  State<EchoNetworkInspectorView> createState() =>
      _EchoNetworkInspectorViewState();
}

class _EchoNetworkInspectorViewState extends State<EchoNetworkInspectorView>
    with SingleTickerProviderStateMixin {
  final _search = TextEditingController();
  var _matchesQuery = compileActivityQuery('');
  late final _tabs = TabController(
    length: InspectorPanel.values.length,
    vsync: this,
  )..addListener(_updatePanel);

  InspectorPanel get _panel => InspectorPanel.values[_tabs.index];

  void _updatePanel() => setState(() {});
  InspectionEntry? _comparison;

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: inspectorTheme(),
    child: Builder(builder: _buildInspector),
  );

  Widget _buildInspector(BuildContext context) {
    final inspector = widget.inspector;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 2,
        title: const Text('ECHO Inspector'),
        actions: [
          ShareCaptureButton(
            label: 'Share capture',
            fileName: 'echo-capture.json',
            events: () => inspector.events,
          ),
          IconButton(
            tooltip: 'Delete all calls',
            onPressed: () => _confirmClear(context),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1050),
            child: ListenableBuilder(
              listenable: inspector,
              builder: (context, _) {
                final all = buildInspectionEntries(inspector.events);
                final visible = all.where(_matches).toList();
                final failures = all.where((row) => row.failed).length;
                final pending = all.where((row) => row.pending).length;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 7, 16, 9),
                      child: Text(
                        '${all.length} ${all.length == 1 ? 'entry' : 'entries'}   ·   $pending in flight   ·   $failures ${failures == 1 ? 'error' : 'errors'}',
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
                          fillColor: theme.colorScheme.surfaceContainerLow,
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
                                ? _showSearchHelp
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
                    if (_comparison case final comparison?)
                      _scopeBanner(
                        'Choose a second call · ${comparison.event.label} ${comparison.title}',
                        Icons.close,
                        () => setState(() => _comparison = null),
                      ),
                    const SizedBox(height: 6),
                    Expanded(child: _content(visible, all.isEmpty)),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return AlertDialog(
          icon: Icon(Icons.delete_outline_rounded, color: colors.error),
          title: const Text('Delete all calls?'),
          content: const Text(
            'This clears the current capture, including requests and WebView events.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete all'),
            ),
          ],
        );
      },
    );
    if (!mounted || confirmed != true) return;
    setState(() => _comparison = null);
    widget.inspector.clear();
  }

  Widget _scopeBanner(String label, IconData icon, VoidCallback clear) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            IconButton(
              tooltip: 'Clear selection',
              onPressed: clear,
              icon: Icon(icon),
            ),
          ],
        ),
      );
  Widget _content(List<InspectionEntry> entries, bool empty) {
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            !widget.inspector.isCapturing
                ? 'Capture is disabled'
                : empty
                ? 'No network activity captured'
                : 'No entries match this search',
          ),
        ),
      );
    }
    return switch (_panel) {
      InspectorPanel.traffic => ListView.separated(
        padding: const EdgeInsets.only(bottom: 80),
        itemCount: entries.length,
        separatorBuilder: (_, _) =>
            const Divider(height: 1, indent: 16, endIndent: 16),
        itemBuilder: (context, index) {
          final entry = entries[entries.length - 1 - index];
          return EntryTile(entry: entry, onTap: () => _open(entry));
        },
      ),
      InspectorPanel.waterfall => CaptureWaterfall(
        entries: entries,
        onTap: _open,
      ),
      InspectorPanel.statistics => CaptureStatistics(entries: entries),
    };
  }

  bool _matches(InspectionEntry entry) =>
      (_comparison == null ||
          entry.isHttp &&
              !entry.pending &&
              entry.session != _comparison?.session) &&
      _matchesQuery(entry);

  Future<void> _open(InspectionEntry entry) async {
    if (_comparison case final comparison?) {
      setState(() => _comparison = null);
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) => Theme(
            data: inspectorTheme(),
            child: CompareCallsPage(before: comparison, after: entry),
          ),
        ),
      );
      return;
    }
    final selection = await Navigator.of(context).push<TimelineSelection>(
      MaterialPageRoute(
        builder: (context) => Theme(
          data: inspectorTheme(),
          child: EntryDetailsPage(
            entry: entry,
            sessionEvents: () => widget.inspector.events
                .where((event) => event.session == entry.session)
                .toList(),
          ),
        ),
      ),
    );
    if (!mounted || selection == null) return;
    _search.clear();
    _tabs.index = InspectorPanel.traffic.index;
    setState(() {
      _matchesQuery = compileActivityQuery('');
      _comparison = entry;
    });
  }

  void _resetSearch() {
    _search.clear();
    setState(() => _matchesQuery = compileActivityQuery(''));
  }

  void _showSearchHelp() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Search traffic'),
      content: const Text(
        'Use words or combine fields such as status:4xx method:POST.\n\n'
        'Fields include status, method, host, path, trace, protocol, source and phase. '
        'Use quotes for values with spaces, such as trace:"Sample order".',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}
