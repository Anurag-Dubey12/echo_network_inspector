import 'package:flutter/material.dart';

import '../models/activity_query.dart';
import '../models/inspection_entry.dart';
import 'entry_tile.dart';

/// The pop-up content: the outcome, the address or message, and a close button.
class CaptureAlertCard extends StatelessWidget {
  const CaptureAlertCard({
    super.key,
    required this.entry,
    required this.more,
    required this.onTap,
    required this.onClose,
  });

  final InspectionEntry entry;

  /// Other matching events since this pop-up appeared.
  final int more;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = entryAccent(context, entry);
    final event = entry.event;
    final title = entry.isHttp
        ? '${statusLabel(entry)} · ${event.label}'
        : [event.label, if (entry.isLog) event.details].nonNulls.join(' · ');
    final text = entry.isHttp || event.payload == null
        ? '${entry.origin}${entry.path}'
        : event.payload!.split('\n').first;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: accent),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('echo-inspector-alert'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 14),
            child: Row(
              children: [
                Icon(
                  entry.failed
                      ? Icons.error_outline
                      : Icons.check_circle_outline,
                  color: accent,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          more == 0 ? title : '$title  +$more more',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (text.isNotEmpty)
                          Text(
                            text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ),
                // A Tooltip needs an Overlay above it, which this may not have.
                IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close, semanticLabel: 'Close alert'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
