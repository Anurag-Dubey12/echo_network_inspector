import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/inspection_entry.dart';
import 'entry_tile.dart';

/// Shows when captured events start and how their durations overlap.
class CaptureWaterfall extends StatelessWidget {
  const CaptureWaterfall({
    super.key,
    required this.entries,
    required this.onTap,
  });

  final List<InspectionEntry> entries;
  final ValueChanged<InspectionEntry> onTap;

  @override
  Widget build(BuildContext context) {
    final ordered = [...entries]..sort((a, b) => a.start.compareTo(b.start));
    final origin = ordered.first.start;
    final range = ordered.fold<int>(
      1,
      (latest, row) => math.max(
        latest,
        row.start.difference(origin).inMicroseconds +
            (row.duration?.inMicroseconds ?? 0),
      ),
    );
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Capture time'),
              Text('0 ms to ${durationLabel(Duration(microseconds: range))}'),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            itemCount: ordered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (context, index) {
              final entry = ordered[index];
              final accent = entryAccent(context, entry);
              final start =
                  (entry.start.difference(origin).inMicroseconds / range).clamp(
                    0.0,
                    1.0,
                  );
              final span = ((entry.duration?.inMicroseconds ?? 0) / range)
                  .clamp(0.0, 1.0);
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onTap(entry),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Text(
                          entry.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: LayoutBuilder(
                          builder: (context, box) {
                            final width = box.maxWidth;
                            final thickness = span == 0 ? 7.0 : 11.0;
                            return Container(
                              height: 16,
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Stack(
                                alignment: Alignment.centerLeft,
                                children: [
                                  Positioned(
                                    left: math.min(
                                      width * start,
                                      math.max(0.0, width - thickness),
                                    ),
                                    width: math.min(
                                      width,
                                      math.max(thickness, width * span),
                                    ),
                                    height: thickness,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: accent,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      SizedBox(
                        width: 72,
                        child: Text(
                          entry.duration == null
                              ? '—'
                              : durationLabel(entry.duration!),
                          textAlign: TextAlign.end,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
