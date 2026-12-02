import 'package:flutter/material.dart';

/// Provides a consistent scroll layout for the entry detail tabs.
class EntryDetailsScroll extends StatelessWidget {
  const EntryDetailsScroll({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 880),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 64),
        children: children,
      ),
    ),
  );
}
