import 'package:flutter/material.dart';

import '../dialogs/search_help_dialog.dart';
import '../inspector_theme.dart';

class TrafficSearchField extends StatelessWidget {
  const TrafficSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 9),
        child: TextField(
          controller: controller,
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
              tooltip:
                  controller.text.isEmpty ? 'Search syntax' : 'Clear search',
              onPressed: controller.text.isEmpty
                  ? () => showSearchHelpDialog(context)
                  : onClear,
              icon: Icon(
                controller.text.isEmpty ? Icons.help_outline : Icons.close,
              ),
            ),
          ),
          onChanged: onChanged,
        ),
      );
}
